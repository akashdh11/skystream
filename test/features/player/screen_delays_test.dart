/// The viewer's audio delay on the real screen: a reconnect keeps it. A new
/// episode starts without it: neutral_progress_test.dart.
library;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';

import 'support/played_film.dart';
import 'support/engine_driver.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

const _file = <StreamResult>[
  StreamResult(url: 'https://a.test/film.mp4', source: 'A'),
];

void main() => onEveryEngine(_cases);

void _cases() {
  late PlayedFilm film;

  setUp(() {
    film = PlayedFilm();
    installEngineMocks(film: film);
  });
  tearDown(removeEngineMocks);

  /// One report of the film that plays.
  Future<void> emit(WidgetTester tester, Map<String, Object?> partial) async {
    await film.emit(partial);
    await tester.pump(const Duration(milliseconds: 400));
  }

  const delay = Duration(milliseconds: -300);

  testWidgets(
    'a reconnect keeps the viewer\'s audio delay',
    variant: texturePlatform,
    (tester) async {
      await pumpPlayer(tester, preloadedStreams: _file);
      await sendFirstFrame(tester);
      final playback = playerHooks(tester).debugPlayback;
      await emit(tester, <String, Object?>{
        'position': 120000,
        'duration': 5400000,
      });
      await playback.setDelays(audio: delay);
      await emit(tester, <String, Object?>{
        'position': 121000,
        'duration': 5400000,
      });
      expect(playback.value.audioDelay, delay);
      expect(audioDelayOn(), delay);

      // The connection drops; recovery reopens over the picture.
      await emit(tester, <String, Object?>{
        'state': 'error',
        'position': 121000,
        'duration': 5400000,
      });
      await settle(tester);
      await tester.pump(const Duration(seconds: 2));
      expect(engineOpens().where((open) => open.plays), hasLength(2));
      expect(playback.value.audioDelay, delay);

      // The new media plays from where the old one stopped.
      await sendEvent(tester, <String, Object?>{
        ...snapshot(position: 121000, duration: 5400000),
      });
      expect(audioDelayOn(), delay);
      await emit(tester, <String, Object?>{
        'position': 122000,
        'duration': 5400000,
      });
      expect(playback.value.audioDelay, delay);

      await emit(tester, <String, Object?>{
        'state': 'paused',
        'position': 122000,
      });
      await tester.pumpWidget(const SizedBox());
    },
  );
}
