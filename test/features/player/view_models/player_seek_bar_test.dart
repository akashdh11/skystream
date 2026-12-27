// What the seek bar shows of a film and of a live stream, and where all of it
// is in the window.
import 'dart:typed_data';
import 'dart:ui' show Locale, Offset, Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/domain/playback_value.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_seek_bar.dart';
import 'package:skystream/features/skip/data/skip_service.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

final _en = lookupAppLocalizations(const Locale('en'));

const _hour = Duration(hours: 1);
const _facts = SeekFacts(device: DeviceClass.phone);

PlaybackValue _film({
  Duration position = Duration.zero,
  Duration length = _hour,
  bool seekable = true,
}) => PlaybackValue(position: position, duration: length, seekable: seekable);

/// Half way through a window of twenty minutes, on segments of ten seconds.
PlaybackValue _window({double fraction = 0.5}) => PlaybackValue(
  position: const Duration(hours: 2),
  duration: const Duration(minutes: 20),
  seekable: true,
  windowFraction: fraction,
  windowStart: const Duration(hours: 1, minutes: 50),
);

SkipSegment _skip(double from, double to) =>
    SkipSegment(startTime: from, endTime: to, type: SkipType.intro);

void main() {
  group('a film', () {
    test('has its thumb where it is', () {
      final bar = SeekBarModel(
        value: _film(position: const Duration(minutes: 15)),
        facts: _facts,
      );
      expect(bar.place, 0.25);
      expect(bar.position, const Duration(minutes: 15));
      expect(bar.seekable, isTrue);
      expect(bar.behind, isNull);
      expect(bar.labelAt(0.25, _en), '15:00');
      expect(bar.spokenAt(0.25, _en), '15 minutes of 1 hour');
    });

    test('says each second in the words of a screen reader', () {
      const length = Duration(minutes: 52, seconds: 10);
      const position = Duration(minutes: 31, seconds: 4);
      final bar = SeekBarModel(
        value: _film(position: position, length: length),
        facts: _facts,
      );
      // The clock of the board, its place worked out and back.
      expect(bar.labelAt(bar.place!, _en), '31:04');
      expect(
        bar.spokenAt(bar.place!, _en),
        '31 minutes 4 seconds of 52 minutes 10 seconds',
      );
      expect(bar.spokenAt(0, _en), '0 seconds of 52 minutes 10 seconds');
      for (final locale in const ['hi', 'kn']) {
        final spoken = bar.spokenAt(
          bar.place!,
          lookupAppLocalizations(Locale(locale)),
        );
        expect(spoken, allOf(contains('31'), contains('52')));
        expect(spoken, isNot(contains('minutes')), reason: locale);
      }
    });

    // The length comes a moment after the film: that is not a live stream, and
    // no bar that is played to its end.
    test('without a length yet has no thumb and can\'t be sought in', () {
      final bar = SeekBarModel(
        value: _film(
          position: const Duration(seconds: 1),
          length: Duration.zero,
        ),
        facts: _facts,
        // The seek of the film before.
        target: const Duration(minutes: 9),
        loaded: const [(0, 1)],
      );
      expect(bar.live, isFalse);
      expect(bar.place, isNull);
      expect(bar.seekable, isFalse);
      expect(bar.position, const Duration(seconds: 1));
      expect(bar.loaded, isEmpty);
      expect(bar.stepped(const Duration(seconds: 10)), isNull);
    });

    test('is no live stream by what an engine says before its picture', () {
      final bar = SeekBarModel(
        value: const PlaybackValue(live: true),
        facts: _facts,
      );
      expect(bar.live, isFalse);
      expect(bar.labelAt(0, _en), '0:00');
    });

    test('that can\'t be sought in shows where it is all the same', () {
      final bar = SeekBarModel(
        value: _film(position: const Duration(minutes: 30), seekable: false),
        facts: _facts,
      );
      expect(bar.place, 0.5);
      expect(bar.seekable, isFalse);
      expect(bar.stepped(const Duration(seconds: 10)), isNull);
    });

    test('shows the finger first, then where a seek is going', () {
      SeekBarModel bar({ScrubState scrub = const ScrubState.off()}) =>
          SeekBarModel(
            value: _film(position: const Duration(minutes: 6)),
            facts: _facts,
            target: const Duration(minutes: 30),
            scrub: scrub,
          );
      expect(bar().place, 0.5);
      expect(bar().position, const Duration(minutes: 30));
      final held = bar(scrub: const ScrubState(0.75, Duration(minutes: 45)));
      expect(held.place, 0.75);
      expect(held.position, const Duration(minutes: 45));
    });

    test('in the making goes back and forward in what is there, without a '
        'thumb', () {
      SeekBarModel at(int seconds, {int? target}) => SeekBarModel(
        value: PlaybackValue(
          position: Duration(seconds: seconds),
          seekable: true,
          stretch: (
            from: const Duration(seconds: 12),
            to: const Duration(minutes: 90),
          ),
        ),
        facts: _facts,
        target: target == null ? null : Duration(seconds: target),
      );
      Duration? stepped(SeekBarModel bar, int seconds) =>
          switch (bar.stepped(Duration(seconds: seconds))) {
            final to? => bar.measure * to,
            null => null,
          };
      final bar = at(4000);
      expect([bar.place, bar.length], [null, Duration.zero]);
      expect([bar.live, bar.seekable, bar.canStep], [false, false, true]);
      expect(stepped(bar, -10), const Duration(seconds: 3990));
      expect(stepped(bar, 10), const Duration(seconds: 4010));
      expect(at(4000, target: 4010).position, const Duration(seconds: 4010));
      expect(
        stepped(at(4000, target: 4010), 10),
        const Duration(seconds: 4020),
      );
      // Its first part that is there, and its last.
      expect(stepped(at(15), -10), const Duration(seconds: 12));
      expect(stepped(at(12), -10), isNull);
      expect(stepped(at(5395), 10), const Duration(minutes: 90));
      expect(stepped(at(5400), 10), isNull);
      // Past the beginning of the last part a step on isn't one back.
      expect(stepped(at(5404), 10), isNull);
      expect(stepped(at(5404), -10), const Duration(seconds: 5394));
      // The server has let go of where it stands.
      expect(stepped(at(4), -10), isNull);
      expect(stepped(at(4), 10), const Duration(seconds: 14));
    });

    test('a step counts from what is shown, and stops at both ends', () {
      SeekBarModel at(Duration position, {Duration? target}) => SeekBarModel(
        value: _film(position: position),
        facts: _facts,
        target: target,
      );
      const step = Duration(minutes: 6);
      expect(at(Duration.zero).stepped(step), closeTo(0.1, 1e-9));
      expect(
        at(Duration.zero, target: step * 2).stepped(step),
        closeTo(0.3, 1e-9),
      );
      expect(at(_hour - step ~/ 2).stepped(step), 1);
      expect(at(Duration.zero).stepped(-step), isNull);
      expect(at(_hour).stepped(step), isNull);
    });

    test('an engine\'s place outside the film stays on the bar', () {
      for (final (position, place) in const [
        (Duration(seconds: -1), 0.0),
        (Duration(hours: 1, seconds: 2), 1.0),
      ]) {
        final bar = SeekBarModel(
          value: _film(position: position),
          facts: _facts,
        );
        expect(bar.place, place);
      }
    });

    test('shows what is loaded on every device', () {
      for (final device in DeviceClass.values) {
        final bar = SeekBarModel(
          value: _film(),
          facts: SeekFacts(device: device),
          loaded: const [(0, 0.4)],
        );
        expect(bar.loaded, const [(0.0, 0.4)], reason: device.name);
      }
    });
  });

  group('the parts to skip', () {
    List<SeekPiece> pieces(List<SkipSegment> segments) => SeekBarModel(
      value: _film(length: const Duration(seconds: 100)),
      facts: SeekFacts(device: DeviceClass.phone, segments: segments),
    ).pieces;

    test('cut the bar into pieces', () {
      expect(pieces(const []), [(start: 0.0, end: 1.0, skip: false)]);
      expect(pieces([_skip(80, 100), _skip(10, 20)]), [
        (start: 0.0, end: 0.1, skip: false),
        (start: 0.1, end: 0.2, skip: true),
        (start: 0.2, end: 0.8, skip: false),
        (start: 0.8, end: 1.0, skip: true),
      ]);
    });

    test('overlap, end before they start or lie outside the film', () {
      expect(
        pieces([_skip(-5, 10), _skip(5, 20), _skip(50, 40), _skip(90, 300)]),
        [
          (start: 0.0, end: 0.1, skip: true),
          (start: 0.1, end: 0.2, skip: true),
          (start: 0.2, end: 0.9, skip: false),
          (start: 0.9, end: 1.0, skip: true),
        ],
      );
    });
  });

  group('a live stream', () {
    const facts = SeekFacts(device: DeviceClass.phone, live: true);

    // The app's word counts, the engine's too, and a length alone is none.
    test('without a window is a line one can do nothing with', () {
      for (final (name, value, facts) in [
        (
          'the app says so, the engine calls it a film of three hours',
          _film(length: const Duration(hours: 3)),
          facts,
        ),
        (
          'the engine says so of a picture',
          const PlaybackValue(live: true, pictured: true),
          _facts,
        ),
        (
          'its window has not come yet',
          const PlaybackValue(duration: Duration(seconds: 25), seekable: true),
          facts,
        ),
      ]) {
        final bar = SeekBarModel(
          value: value,
          facts: facts,
          loaded: const [(0, 1)],
        );
        expect(bar.live, isTrue, reason: name);
        expect(bar.place, isNull, reason: name);
        expect(bar.seekable, isFalse, reason: name);
        expect(bar.window, isNull, reason: name);
        expect(bar.behind, isNull, reason: name);
        expect(bar.loaded, isEmpty, reason: name);
        expect(bar.stepped(const Duration(seconds: 10)), isNull, reason: name);
      }
    });

    test('with one is the window, and says how far behind live it is', () {
      final bar = SeekBarModel(
        value: _window(),
        facts: facts,
        // Of a film, not of a window.
        loaded: const [(0, 1)],
      );
      expect(bar.place, 0.5);
      expect(bar.seekable, isTrue);
      expect(bar.window, const Duration(minutes: 20));
      expect(bar.behind, const Duration(minutes: 10));
      expect(bar.labelAt(0.5, _en), '−10:00');
      expect(bar.spokenAt(0.5, _en), '10 minutes behind live');
      expect(bar.loaded, isEmpty);
      expect(bar.pieces, hasLength(1));
    });

    test('is live a little before the edge', () {
      final bar = SeekBarModel(value: _window(fraction: 0.995), facts: facts);
      expect(bar.behind, isNull);
      expect(bar.labelAt(0.995, _en), 'LIVE');
      expect(bar.spokenAt(0.995, _en), 'LIVE');
      expect(
        bar.labelAt(0.995, lookupAppLocalizations(const Locale('hi'))),
        'लाइव',
      );
    });

    test('can be played from its first end to its last', () {
      final bar = SeekBarModel(value: _window(), facts: facts);
      expect(bar.nearest(0), 0);
      expect(bar.nearest(1), 1);
      final oldest = SeekBarModel(value: _window(fraction: 0), facts: facts);
      expect(oldest.stepped(const Duration(seconds: -10)), isNull);
      expect(oldest.stepped(const Duration(seconds: 10)), isNotNull);
    });

    test('shows where a seek is going, in its window', () {
      final bar = SeekBarModel(
        value: _window(),
        facts: facts,
        target: const Duration(hours: 2, minutes: 5),
      );
      expect(bar.place, 0.75);
    });
  });

  test('says for a screen reader what the clock shows, and what a press on it '
      'does', () {
    final bar = SeekBarModel(
      value: _film(position: const Duration(minutes: 15)),
      facts: _facts,
    );
    expect(bar.spoken(_en), '15 minutes of 1 hour');
    expect(bar.spoken(_en, remaining: true), '45 minutes left of 1 hour');
    expect(bar.clockDoes(_en), 'Show time left');
    expect(bar.clockDoes(_en, remaining: true), 'Show time played');
    final channel = SeekBarModel(
      value: _window(),
      facts: const SeekFacts(device: DeviceClass.phone, live: true),
    );
    expect(channel.spoken(_en, remaining: true), channel.spoken(_en));
    expect(channel.clockDoes(_en, remaining: true), 'Go to live');
  });

  test('says as much as a moment ago until its clock turns', () {
    SeekBarModel at(int ms, {double loaded = 0.5, ScrubState? scrub}) =>
        SeekBarModel(
          value: _film(position: Duration(milliseconds: ms)),
          facts: _facts,
          loaded: [if (loaded > 0) (0, loaded)],
          scrub: scrub ?? const ScrubState.off(),
        );
    final shown = at(5000);
    expect(shown.saysAsMuch(at(5990, loaded: 0.6)), isTrue);
    expect(shown.saysAsMuch(at(6000)), isFalse);
    expect(shown.saysAsMuch(at(4990)), isFalse);
    expect(shown.saysAsMuch(at(5000, loaded: 0)), isFalse);
    expect(
      shown.saysAsMuch(
        at(5000, scrub: const ScrubState(0.5, Duration(minutes: 30))),
      ),
      isFalse,
    );
    SeekBarModel live(double place) => SeekBarModel(
      value: _window(fraction: place),
      facts: const SeekFacts(device: DeviceClass.phone, live: true),
    );
    expect(live(0.5).saysAsMuch(live(0.4999)), isTrue);
    expect(live(0.5).saysAsMuch(live(0.51)), isFalse, reason: '12 s of 20 min');
    expect(live(1).behind, live(0.995).behind, reason: 'both are live');
    expect(live(1).saysAsMuch(live(0.995)), isFalse, reason: '6 s of the line');
  });

  test('a picture is old when it shows another part of the film', () {
    final picture = SeekPicture(Uint8List(0), const Duration(minutes: 1));
    bool old(int seconds) => ScrubState(
      0.5,
      Duration(seconds: seconds),
      picture: picture,
    ).pictureIsOld;
    expect(old(50), isFalse);
    expect(old(70), isFalse);
    expect(old(49), isTrue);
    expect(old(71), isTrue);
    expect(const ScrubState(0.5, Duration.zero).pictureIsOld, isFalse);
  });

  test('two bars that show the same are equal', () {
    SeekBarModel bar({int minutes = 5, double end = 90, double loaded = 0.5}) =>
        SeekBarModel(
          value: _film(position: Duration(minutes: minutes)),
          facts: SeekFacts(
            device: DeviceClass.phone,
            segments: [_skip(10, end)],
          ),
          loaded: [(0, loaded)],
        );
    expect(bar(), bar());
    expect(bar().hashCode, bar().hashCode);
    expect(bar(minutes: 6), isNot(bar()));
    expect(bar(end: 91), isNot(bar()));
    expect(bar(loaded: 0.6), isNot(bar()));
  });

  group('drawn', () {
    const phone = PlayerMetrics(
      device: DeviceClass.phone,
      window: Size(844, 390),
    );
    const desktop = PlayerMetrics(
      device: DeviceClass.desktop,
      window: Size(1440, 810),
    );
    const tv = PlayerMetrics(device: DeviceClass.tv, window: Size(960, 540));

    SeekBarModel bar({
      Duration position = const Duration(minutes: 30),
      ScrubState scrub = const ScrubState.off(),
      List<SkipSegment> segments = const [],
      List<(double, double)> loaded = const [],
    }) => SeekBarModel(
      value: _film(position: position),
      facts: SeekFacts(device: DeviceClass.phone, segments: segments),
      scrub: scrub,
      loaded: loaded,
    );

    test('at rest: the line, what is played, and a round thumb on it', () {
      for (final metrics in [phone, desktop, tv]) {
        final shapes = SeekBarShapes(bar(), metrics);
        final track = metrics.seekTrack;
        expect(shapes.runs.single.line, track);
        expect(
          shapes.runs.single.played,
          Rect.fromLTRB(track.left, track.top, track.center.dx, track.bottom),
        );
        expect(shapes.thumb!.center, track.center);
        expect(shapes.thumb!.size, metrics.thumb);
        expect(shapes.ringed, isFalse);
        expect(shapes.line, isNull);
        expect(shapes.told, isNull);
      }
    });

    // A TV is watched from three metres. The ring is the thumb's: one round the
    // whole bar would answer the same question twice.
    test(
      'with the focus: a larger thumb with a ring, on a TV the time too',
      () {
        final onTv = SeekBarShapes(bar(), tv, focused: true);
        expect(onTv.thumb!.width, 18);
        expect(onTv.thumb!.width, greaterThan(tv.thumb.width));
        expect(onTv.thumb!.width, greaterThan(phone.thumb.width));
        expect(onTv.ringed, isTrue);
        expect(onTv.told, 0.5);
        expect(onTv.runs.single.line, tv.seekTrack);
        final atADesk = SeekBarShapes(bar(), desktop, focused: true);
        expect(atADesk.thumb!.width, 16);
        expect(atADesk.ringed, isTrue);
        expect(atADesk.told, isNull);
      },
    );

    test('while a remote seeks with the bar alone: the time, no ring', () {
      final shapes = SeekBarShapes(bar(), tv, timed: true);
      expect(shapes.told, 0.5);
      expect(shapes.ringed, isFalse);
      expect(shapes.thumb!.size, tv.thumb);
    });

    test('under a finger: a slim thumb, the piece it is on is thicker', () {
      final shapes = SeekBarShapes(
        bar(
          segments: [_skip(0, 360)],
          scrub: const ScrubState(0.75, Duration(minutes: 45)),
        ),
        phone,
        // It has the focus as well: the finger counts.
        focused: true,
      );
      expect([for (final run in shapes.runs) run.line.height], [4, 12]);
      expect([for (final run in shapes.runs) run.skip], [true, false]);
      expect(shapes.thumb!.size, const Size(3, 18));
      expect(
        shapes.thumb!.center.dx,
        phone.seekTrack.left + 0.75 * phone.seekTrack.width,
      );
      expect(shapes.ringed, isFalse);
      expect(shapes.told, 0.75);
      expect(shapes.line, isNull);
    });

    test('under a mouse: a line where it is, and the time there', () {
      final x = desktop.seekTrack.left + desktop.seekTrack.width / 4;
      final shapes = SeekBarShapes(bar(), desktop, pointer: x);
      expect(shapes.line!.center.dx, x);
      expect(shapes.told, 0.25);
      // The film is where it was.
      expect(shapes.thumb!.center, desktop.seekTrack.center);
      expect(shapes.thumb!.size, desktop.thumb);
      expect(shapes.runs.single.line.height, 6);
      expect(shapes.line!.height, 6);
      // Nobody would see white on what is played.
      expect(shapes.lineColor, desktop.gap);
      final ahead = desktop.seekTrack.right - 9;
      expect(
        SeekBarShapes(bar(), desktop, pointer: ahead).lineColor,
        desktop.icon,
      );

      final dead = SeekBarModel(
        value: const PlaybackValue(live: true, pictured: true),
        facts: _facts,
      );
      final over = SeekBarShapes(dead, desktop, pointer: x);
      expect(over.line, isNull);
      expect(over.told, isNull);
      expect(over.thumb, isNull);
      expect(over.runs.single.line, desktop.seekTrack);
      expect(over.runs.single.played, isNull);
    });

    test('in pieces: a gap between two, and what is loaded in each', () {
      final track = phone.seekTrack;
      final shapes = SeekBarShapes(
        bar(
          position: Duration.zero,
          segments: [_skip(900, 1800)],
          loaded: const [(0.2, 0.3), (0.9, 1)],
        ),
        phone,
      );
      final lines = [for (final run in shapes.runs) run.line];
      double x(double place) => track.left + place * track.width;
      expect(lines.map((line) => line.left), [x(0), x(0.25), x(0.5)]);
      expect(lines.map((line) => line.right), [
        x(0.25) - phone.pieceGap,
        x(0.5) - phone.pieceGap,
        x(1),
      ]);
      expect(
        [
          for (final run in shapes.runs)
            [for (final part in run.loaded) (part.left, part.right)],
        ],
        [
          [(x(0.2), x(0.25) - phone.pieceGap)],
          [(x(0.25), x(0.3))],
          [(x(0.9), x(1))],
        ],
      );
      expect(shapes.runs.map((run) => run.played), everyElement(isNull));
    });

    test('a part to skip is seen however short it is', () {
      final shapes = SeekBarShapes(bar(segments: [_skip(100, 101)]), phone);
      expect(shapes.runs[1].skip, isTrue);
      expect(shapes.runs[1].line.width, greaterThanOrEqualTo(2));
    });

    test('the time and the picture stay over the thumb and in the window', () {
      for (final place in const [0.0, 0.5, 1.0]) {
        final shapes = SeekBarShapes(
          bar(scrub: ScrubState(place, _hour * place)),
          phone,
        );
        final bubble = shapes.bubble(60);
        final picture = shapes.picture;
        final window = Offset.zero & phone.window;
        for (final box in [bubble, picture]) {
          expect(window.contains(box.topLeft), isTrue, reason: '$place');
          expect(window.contains(box.bottomRight), isTrue, reason: '$place');
        }
        expect(bubble.bottom, lessThan(shapes.thumb!.top));
        expect(picture.bottom, lessThan(bubble.top));
        expect(picture.size, const Size(240, 135));
        if (place == 0.5) {
          expect(bubble.center.dx, phone.seekTrack.center.dx);
          expect(picture.center.dx, phone.seekTrack.center.dx);
        }
      }
    });
  });
}
