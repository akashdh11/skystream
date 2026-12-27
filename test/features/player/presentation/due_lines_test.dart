// The lines of a subtitle file come and go by the film's clock, and nobody hears
// of anything in between.

import 'dart:convert' show utf8;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show debugMonotonicMicros;
import 'package:skystream/features/player/data/player_platform_service.dart';
import 'package:skystream/features/player/presentation/due_lines.dart';

import '../support/film_session.dart';
import '../support/neutral_player_harness.dart';
import '../vlc_screen_harness.dart';

const _file =
    'WEBVTT\n\n00:01.000 --> 00:04.000\nOne\n\n'
    '00:06.000 --> 00:07.000\nTwo\n';

void main() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  Future<(FilmSession, DueLines)> open(WidgetTester tester) async {
    final film = FilmSession(
      PlayerFormFactor.desktop,
      served: (url, headers) async => utf8.encode(_file),
    )..make();
    await film.play(tester);
    final files = film.session.tracks.sideCars;
    await files.select(
      files.addViewerTrack(Uri.parse('https://site.test/one.vtt')),
    );
    final lines = DueLines(film.session.playback, files);
    expect(lines.value.single.text, 'One');
    return (film, lines);
  }

  testWidgets('it tells of a line that comes or goes, and of nothing else', (
    tester,
  ) async {
    final (film, lines) = await open(tester);
    var told = 0;
    lines.addListener(() => told++);
    // The engine says several times a second where it is.
    for (var ms = 1600; ms < 3000; ms += 200) {
      debugMonotonicMicros = (ms - 1500) * 1000;
      await report(tester, film.engine, position: Duration(milliseconds: ms));
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(told, 0);
    expect(lines.value.single.text, 'One');
    lines.dispose();
    await film.dispose(tester);
  });

  testWidgets('closed in the middle of a line, it waits for no other', (
    tester,
  ) async {
    final (film, lines) = await open(tester);
    // A timer that goes on would fail the test at its end.
    lines.dispose();
    await film.dispose(tester);
  });
}
