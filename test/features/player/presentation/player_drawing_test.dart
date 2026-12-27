// What the app draws while a film plays: nothing at all with its controls
// hidden, and once a second the clock and the seek bar alone with them up. Each
// frame of the app over a playing film costs a weak TV a picture of the film.
//
// A test draws a frame only when one was asked for, so the frames asked for are
// the frames drawn. They are counted as the perf harness counts them
// (`integration_test/perf/support/frame_requests.dart`).
import 'dart:convert';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/core/models/torrent_status.dart';
import 'package:skystream/features/player/application/side_car_fetch.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/seek_bar.dart';
import 'package:skystream/features/skip/data/skip_service.dart';

import '../../../../integration_test/perf/support/frame_requests.dart';
import '../support/film_session.dart';
import '../support/neutral_player_harness.dart';
import '../support/player_finders.dart';
import '../support/whole_player.dart';
import '../vlc_screen_harness.dart';

/// Counts the frames that are asked for, remembers who asked for the first, and
/// finds what each of them has painted anew.
class _Binding extends AutomatedTestWidgetsFlutterBinding {
  final requests = FrameRequestCounter();
  StackTrace? first;

  /// Is told who made each layer that a frame has painted anew. Null: nobody
  /// looks.
  void Function(Object? creator)? onPainted;

  /// The pictures of the last frame. Whatever is painted anew makes new ones.
  var _pictures = <PictureLayer>{};

  @override
  void drawFrame() {
    super.drawFrame();
    look();
  }

  void look() {
    final pictures = <PictureLayer>{};
    void visit(ContainerLayer within, Object? creator) {
      final painter = within.debugCreator ?? creator;
      for (var at = within.firstChild; at != null; at = at.nextSibling) {
        if (at is PictureLayer) {
          pictures.add(at);
          if (!_pictures.contains(at)) onPainted?.call(painter);
        } else if (at is ContainerLayer) {
          visit(at, painter);
        }
      }
    }

    for (final view in renderViews) {
      if (view.debugLayer case final ContainerLayer top?) visit(top, null);
    }
    _pictures = pictures;
  }

  @override
  void scheduleFrame() {
    if (!hasScheduledFrame) first ??= StackTrace.current;
    requests.record(alreadyScheduled: hasScheduledFrame);
    super.scheduleFrame();
  }

  @override
  void scheduleForcedFrame() {
    first ??= StackTrace.current;
    requests.record(alreadyScheduled: hasScheduledFrame, forced: true);
    super.scheduleForcedFrame();
  }
}

/// What was drawn in some stretch of time.
typedef _Drawn = ({
  int frames,

  /// The layers that were painted anew, by the part of the player they are.
  List<String> painted,
  int screenBuilds,
  StackTrace? first,
});

final _parts = <String, Finder>{
  'seek bar': find.byType(SeekBar),
  'clock': find.byKey(PlayerKeys.clock),
};

String _partOf(Object? creator) {
  if (creator case DebugCreator(:final element)) {
    for (final MapEntry(key: name, value: finder) in _parts.entries) {
      final part = finder.evaluate().toSet();
      if (part.contains(element)) return name;
      var within = false;
      element.visitAncestorElements((above) {
        within = part.contains(above);
        return !within;
      });
      if (within) return name;
    }
  }
  return 'something else: $creator';
}

/// [time] of a film whose engine says four times a second where it is and how much
/// it has loaded, which is as often as one of the port may.
Future<_Drawn> _watch(
  _Binding binding,
  WidgetTester tester,
  WholePlayer player, {
  Duration time = const Duration(seconds: 10),
  bool paused = false,
}) async {
  final from = playerHooks(tester).debugPlayback.value.position;
  const ahead = Duration(seconds: 30);
  // The first word of what is loaded is drawn when it comes.
  await report(
    tester,
    player.engine,
    position: from,
    paused: paused,
    buffered: from + ahead,
  );
  await tester.pump();
  binding.first = null;
  final frames = binding.requests.total;
  final builds = playerHooks(tester).debugBuildCount;
  final painted = <String>[];
  binding
    ..look()
    ..onPainted = (creator) => painted.add(_partOf(creator));
  try {
    const quarter = Duration(milliseconds: 250);
    for (var gone = quarter; gone <= time; gone += quarter) {
      await playFor(tester, quarter);
      final at = paused ? from : from + gone;
      await report(
        tester,
        player.engine,
        position: at,
        paused: paused,
        buffered: at + ahead,
      );
    }
  } finally {
    binding.onPainted = null;
  }
  return (
    frames: binding.requests.total - frames,
    painted: painted,
    screenBuilds: playerHooks(tester).debugBuildCount - builds,
    first: binding.first,
  );
}

void _expectNothing(_Drawn drawn) {
  expect(drawn.frames, 0, reason: 'the first was asked for by\n${drawn.first}');
  expect(drawn.painted, isEmpty);
  expect(drawn.screenBuilds, 0);
}

/// Two lines in the first ten seconds that are watched.
const _lines = '''
1
00:00:04,000 --> 00:00:06,000
Who is there?

2
00:00:08,000 --> 00:00:09,500
Nobody.
''';

void main() {
  final binding = _Binding();

  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  for (final seat in [Seat.phone, Seat.tv]) {
    group('on a ${seat.name}', () {
      WholePlayer film() => WholePlayer(seat);

      playerTest('a film with its controls hidden draws nothing', film, (
        tester,
        player,
      ) async {
        await player.hide(tester);
        _expectNothing(await _watch(binding, tester, player));
      }, semantics: false);

      playerTest('nor does a paused one', film, (tester, player) async {
        await report(tester, player.engine, paused: true);
        await settle(tester);
        playerHooks(tester).debugChrome.dismiss();
        await settle(tester);
        _expectNothing(await _watch(binding, tester, player, paused: true));
      }, semantics: false);

      playerTest(
        'a subtitle file is drawn as a line comes and goes, and at no other '
        'time',
        () => WholePlayer(
          seat,
          overrides: [
            sideCarFetchProvider.overrideWithValue(
              (_, _) async => utf8.encode(_lines),
            ),
          ],
        ),
        (tester, player) async {
          final files = player.session(tester).tracks.sideCars;
          await files.select(
            files.addViewerTrack(Uri.parse('https://site.test/film.srt')),
          );
          await player.hide(tester);
          await report(tester, player.engine);
          final drawn = await _watch(binding, tester, player);
          expect(drawn.frames, 4, reason: '${drawn.painted}');
          // The page's own layer in each of them, which is the picture and nothing
          // else, and the line in the two in which one comes.
          expect(drawn.painted, hasLength(4 + 2));
          for (final part in _parts.keys) {
            expect(drawn.painted, isNot(contains(part)));
          }
          expect(drawn.screenBuilds, 0);
        },
        semantics: false,
      );

      playerTest(
        'the figures of a torrent whose card is closed draw nothing',
        film,
        (tester, player) async {
          var asked = 0;
          TorrentStatus figures() => TorrentStatus(
            title: 'Harbour Lights 1080p',
            status: 'Torrent working',
            downloadSpeed: 2500000 + 1000.0 * ++asked,
            uploadSpeed: 0,
            seeds: 142 + asked,
            peers: 180,
            totalSize: 1000000000,
            bytesRead: 3000000,
            loadedBytes: 250000000 + asked,
            data: const {},
          );
          player.torrentSays = figures;
          await player.seeds(tester, figures());
          await player.hide(tester);
          final before = asked;
          final drawn = await _watch(binding, tester, player);
          expect(asked, greaterThan(before + 1), reason: 'they do arrive');
          _expectNothing(drawn);
        },
        semantics: false,
      );

      playerTest(
        'the skip chip is drawn as it comes and as it goes, and at no other '
        'time',
        () => WholePlayer(
          seat,
          episode: secondEpisode,
          segments: [
            SkipSegment(startTime: 60, endTime: 160, type: SkipType.intro),
          ],
        ),
        (tester, player) async {
          final chip = find.byKey(PlayerKeys.skipChip);
          await player.hide(tester);
          await report(
            tester,
            player.engine,
            position: const Duration(seconds: 70),
          );
          await settle(tester);
          expect(chip, findsOneWidget);
          final drawn = await _watch(
            binding,
            tester,
            player,
            time: const Duration(seconds: 8),
          );
          expect(chip, findsOneWidget);
          _expectNothing(drawn);

          // Its ten seconds are over, and the part goes on without it.
          await tester.pump(const Duration(seconds: 2));
          await settle(tester);
          expect(chip, findsNothing);
          final after = await _watch(binding, tester, player);
          expect(after.frames, 0, reason: '${after.painted}\n${after.first}');
        },
        semantics: false,
      );

      playerTest(
        'with the bars up the clock and the seek bar are drawn once a second, '
        'and nothing else',
        film,
        (tester, player) async {
          playerHooks(tester).debugChrome.poke(hold: true);
          await settle(tester);
          final drawn = await _watch(binding, tester, player);
          expect(drawn.painted.toSet(), {'clock', 'seek bar'});
          for (final part in ['clock', 'seek bar']) {
            expect(
              drawn.painted.where((painted) => painted == part),
              hasLength(10),
              reason: '$part: ${drawn.painted}',
            );
          }
          expect(drawn.frames, 10);
          expect(drawn.screenBuilds, 0);
        },
        semantics: false,
      );
    });
  }
}
