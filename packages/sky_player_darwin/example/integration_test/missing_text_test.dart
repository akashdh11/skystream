// AVPlayer ends a film, says that it can "no longer be played" (-11867), and
// doesn't say why.
//
// It does so where the server hasn't got the list of the text that is on: each
// quality names that text, so it takes one after the other away. Whether it says
// that or names the 404 is a race of its own. It says the same now and then of a
// film that is fine. A change that knew only one of the two broke the other, so
// both are here.
//
// Serve the media from the repository's root:
//   python3 tool/qoe/server.py tool/qoe/media $QOE_PORT --bind 127.0.0.1
// and here, in example/:
//   flutter test integration_test/missing_text_test.dart -d macos --dart-define=QOE_PORT=$QOE_PORT
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/doors.dart';
import 'support/films.dart';
import 'support/harness.dart';

const _diagnostics = SkyPlayerDarwinDiagnostics();
const _second = Duration(seconds: 1);

/// Nobody has put this one there.
const _list = 'sub_eng/index';

void main() {
  startDeviceTests();

  Future<(Door, Rig)> show(WidgetTester tester) async {
    final door = await Door.open(await Origin.start('text'))
      ..lacks = ((path) => path.contains(_list));
    final rig = Rig();
    await rig.show(tester);
    return (door, rig);
  }

  Future<void> open(Door door, Rig rig, TrackPreferences wishes) =>
      rig.engine.open(
        RemoteSource(
          uri: door.uri('hls/master.m3u8'),
          mediaType: MediaType.hls,
        ),
        budget: deviceBudget,
        preferences: wishes,
      );

  TrackInfo? textOf(Rig rig) => rig.engine.tracks
      .where((it) => it.ref.type == TrackType.text && it.selected)
      .firstOrNull;

  // Where qualities share a list, AVPlayer says -11867 in some openings and names
  // the 404 in the others, and no server decides which (27.3 on a Mac: with
  // nothing else in the app in four of ten). Whoever takes the first for a lost
  // connection opens the film once more with the same text, and ends it if the
  // same comes again. So this goes on until it has come three times.
  testWidgets('the wished text is missing: each time the film is opened once '
      'with it and once without', (tester) async {
    final (door, rig) = await show(tester);
    Future<int> said() async {
      const line = 'item.status=failed err=AVFoundationErrorDomain/-11867';
      return (await _diagnostics.countInLog([line]))![line]!;
    }

    final openings = <int>[];
    final before = await said();
    var times = 0;
    do {
      for (var time = 0; time < 20; time++) {
        final late = Duration(milliseconds: time % 10 * 10);
        door.thinks = (path) => path.contains(_list) ? late : Duration.zero;
        // The film before may still ask for something, so none is forgotten.
        final earlier = door.openings.length;
        await open(
          door,
          rig,
          const TrackPreferences(subtitleLanguages: ['en']),
        );
        await rig.until('it plays', () => rig.plays);
        openings.add(door.openings.length - earlier);
        expect(textOf(rig), isNull);
        expect(rig.now.route, 'aether.bypass');
      }
      times = await said() - before;
    } while (!isSimulator && times < 3 && openings.length < 600);
    debugPrint('TEXT wished: -11867 $times times, opened $openings');
    expect(rig.failures, isEmpty);
    expect(openings, everyElement(2));
    // Else this has shown nothing.
    if (!isSimulator) expect(times, greaterThanOrEqualTo(3));
  }, timeout: const Timeout(Duration(minutes: 6)));

  // In the simulator it names the 404 every time, and there that means a film
  // whose own files are gone.
  if (isSimulator) return;

  // It always says -11867 where a missing text is chosen once it has the film's
  // lists, and before it has a part of the picture. The engine knows nothing of
  // this one, and to it the server has all of the film.
  testWidgets('nothing of the film is missing: it is opened again', (
    tester,
  ) async {
    final (door, rig) = await show(tester);
    door.thinks = (path) => path.contains(_list)
        ? const Duration(milliseconds: 100)
        : path.endsWith('.m3u8')
        ? Duration.zero
        : _second * 3;
    await open(door, rig, const TrackPreferences());
    var texts = <String>[];
    while (!texts.contains('English')) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      texts = (await _diagnostics.textsInAVPlayer()).offered;
    }
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await _diagnostics.textsInAVPlayer(putOn: texts.indexOf('English'));
    await rig.playsOn(seconds: 1);
    debugPrint('TEXT of nobody: opened ${door.openings.length} times');
    expect(rig.failures, isEmpty);
    expect(door.openings, hasLength(2));
    expect(textOf(rig), isNull);
    expect(rig.now.route, 'aether.bypass');
  });
}
