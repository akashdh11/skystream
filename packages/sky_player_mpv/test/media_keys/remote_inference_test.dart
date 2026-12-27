import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/src/media_keys/remote_inference.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

const _length = Duration(minutes: 40);
const _middle = Duration(minutes: 20);

MediaMetadata _film({bool hasNext = false, bool hasPrevious = false}) =>
    MediaMetadata(title: 'Film', hasNext: hasNext, hasPrevious: hasPrevious);

void main() {
  late RemoteInference remote;
  late int now;

  /// Milliseconds go by.
  void later(int ms) => now += ms * 1000;

  setUp(() {
    remote = RemoteInference(appName: 'Player');
    now = 0;
    later(60000);
  });

  void asked(MpvAsk ask, {Duration? to}) => remote.asked(ask, now, to: to);
  void answered(MpvAsk ask) => remote.answered(ask, now);
  RemoteCommand? pauses() => remote.pauseChanged(paused: true, nowMicros: now);
  RemoteCommand? plays() => remote.pauseChanged(paused: false, nowMicros: now);
  RemoteJump? jumped(
    Duration from,
    Duration to, {
    Duration length = _length,
    bool isAtEnd = false,
    bool isLive = false,
  }) => remote.jumped(
    from: from,
    to: to,
    length: length,
    isAtEnd: isAtEnd,
    isLive: isLive,
    nowMicros: now,
  );

  /// Where mpv goes when a chapter is asked for behind the last one.
  RemoteJump? pressNext(Duration from) => jumped(from, _length);

  /// Where mpv goes with `add chapter -1`: to the start of the chapter, or
  /// within five seconds of it to the one before.
  RemoteJump? pressPrevious(Duration from) {
    final [first, second] = [
      for (final chapter in remote.chapters)
        Duration(microseconds: ((chapter['time']! as double) * 1e6).round()),
    ];
    final isEarly = from < second + const Duration(seconds: 5);
    return jumped(from, isEarly ? first : second);
  }

  const handledPause = RemoteCommand(RemoteAction.pause, handled: true);
  const handledPlay = RemoteCommand(RemoteAction.play, handled: true);
  const next = RemoteCommand(RemoteAction.next);
  const previous = RemoteCommand(RemoteAction.previous);
  RemoteJump seekTo(Duration position) => (
    command: RemoteCommand(
      RemoteAction.seekTo,
      position: position,
      handled: true,
    ),
    goBackTo: null,
  );

  group('play and pause', () {
    test('an unasked pause becomes a handled remote pause', () {
      expect(pauses(), handledPause);
      later(2000);
      expect(plays(), handledPlay);
    });

    test('our own pause is not echoed', () {
      asked(MpvAsk.pause);
      later(3);
      expect(pauses(), isNull);
      later(2000);
      asked(MpvAsk.play);
      later(3);
      expect(plays(), isNull);
    });

    test('a press right behind our own play is told', () {
      asked(MpvAsk.play);
      later(200);
      expect(pauses(), handledPause);
    });

    test('what was asked for explains half a second, and no more', () {
      asked(MpvAsk.pause);
      later(500);
      expect(pauses(), isNull);
      later(1);
      expect(pauses(), handledPause);
    });

    test('an mpv that answers late still did what it was asked for', () {
      asked(MpvAsk.pause);
      later(4000);
      answered(MpvAsk.pause);
      later(3);
      expect(pauses(), isNull);
    });

    test('a frame step is not a remote command', () {
      asked(MpvAsk.frameStep);
      later(2);
      expect(plays(), isNull);
      // The next picture may have to come from the server first.
      later(3000);
      expect(pauses(), isNull);

      later(1000);
      expect(plays(), handledPlay);
      later(1000);
      expect(pauses(), handledPause);
    });

    test('a frame step that mpv said nothing of hides no later press', () {
      asked(MpvAsk.frameStep);
      later(5000);
      expect(plays(), handledPlay);
      later(1000);
      expect(pauses(), handledPause);

      asked(MpvAsk.frameStep);
      later(5000);
      asked(MpvAsk.play);
      expect(plays(), isNull);
      later(1000);
      expect(pauses(), handledPause);
    });

    test('a film that is loaded again pauses nothing by itself', () {
      asked(MpvAsk.load);
      later(100);
      expect(pauses(), isNull);
      // The server takes its time, and the viewer pauses.
      later(5000);
      expect(plays(), handledPlay);
    });
  });

  group('stop', () {
    const handledStop = RemoteCommand(RemoteAction.stop, handled: true);

    test('an unasked stop becomes a handled remote stop', () {
      expect(remote.fileStopped(), handledStop);
    });

    test('our own stop is not echoed, however long mpv takes to leave', () {
      asked(MpvAsk.stop);
      later(5000);
      expect(remote.fileStopped(), isNull);
    });

    test('a film that another one replaces was not stopped by the viewer', () {
      asked(MpvAsk.load);
      later(5000);
      expect(remote.fileStopped(), isNull);
      remote.fileStarted();
      // The engine can read the answer behind that. The keyboard's stop key,
      // while the next one still loads.
      answered(MpvAsk.load);
      expect(remote.fileStopped(), handledStop);
    });
  });

  group('what mpv is given', () {
    test('the made-up chapters follow the metadata', () {
      List<Object?> times() => [for (final c in remote.chapters) c['time']];
      expect(times(), isEmpty);
      remote.metadata = _film();
      expect(times(), isEmpty);
      remote.metadata = _film(hasNext: true);
      expect(times(), [0.25]);
      remote.metadata = _film(hasPrevious: true);
      expect(times(), [0.25, 0.5]);
      remote.metadata = _film(hasNext: true, hasPrevious: true);
      expect(times(), [0.25, 0.5]);
      remote.metadata = null;
      expect(times(), isEmpty);
    });

    test('the title and the subtitle make one line', () {
      String line(String title, [String? subtitle]) {
        remote.metadata = MediaMetadata(title: title, subtitle: subtitle);
        return remote.title;
      }

      expect(line('A Film'), 'A Film');
      expect(line('A Show', 'S1 E2'), 'A Show \u2013 S1 E2');
      expect(line('A Show', ''), 'A Show');
      expect(
        line('The "Film",\nPart\t2\r\n', '  E3 '),
        'The "Film", Part 2 – E3',
      );
      expect(line('\u0641\u064A\u0644\u0645', r'${path}'), 'فيلم – \${path}');
      expect(line('a\u0000b'), 'a b');
    });

    test('without a title it is the name of the app, never an address', () {
      expect(remote.title, 'Player');
      remote.metadata = const MediaMetadata(title: ' \n', subtitle: 'S1 E2');
      expect(remote.title, 'Player \u2013 S1 E2');
    });
  });

  group('jumps', () {
    test('an unasked seek becomes a handled remote seekTo', () {
      const to = Duration(minutes: 5);
      expect(jumped(_middle, to), seekTo(to));
      remote.metadata = _film(hasNext: true, hasPrevious: true);
      expect(jumped(to, _middle), seekTo(_middle));
    });

    test('our own seek is not echoed, however late it begins', () {
      const to = Duration(minutes: 5);
      asked(MpvAsk.seek, to: to);
      later(3);
      expect(jumped(_middle, to), isNull);
      later(2000);
      asked(MpvAsk.seek, to: _middle);
      later(2000);
      expect(jumped(to, _middle), isNull);
      later(2000);
      final from = _middle + const Duration(seconds: 2);
      expect(jumped(from, _middle), seekTo(_middle), reason: 'only once');
    });

    test(
      'each of our quick seeks is ours, also when the next is asked for',
      () {
        // The viewer drags the app's own bar to the end of the film and back.
        remote.metadata = _film(hasNext: true, hasPrevious: true);
        const last = Duration(minutes: 39, seconds: 59, milliseconds: 900);
        asked(MpvAsk.seek, to: last);
        asked(MpvAsk.seek, to: _middle);
        later(5);
        expect(jumped(const Duration(minutes: 5), last), isNull);
        later(20);
        expect(jumped(last, _middle), isNull);
        later(20);
        expect(pressNext(_middle), (command: next, goBackTo: _middle));
      },
    );

    test('a seek that mpv leaves out for the next one hides no press', () {
      remote.metadata = _film(hasNext: true);
      asked(MpvAsk.seek, to: _length);
      asked(MpvAsk.seek, to: _middle);
      later(5);
      expect(jumped(Duration.zero, _middle), isNull);
      later(20);
      expect(pressNext(_middle), (command: next, goBackTo: _middle));
    });

    test('a quick seek and the exact one behind it are both ours', () {
      // The viewer drags the app's own bar to the end, and lets go.
      remote.metadata = _film(hasNext: true);
      const last = Duration(minutes: 39, seconds: 59, milliseconds: 900);
      asked(MpvAsk.seek, to: last);
      asked(MpvAsk.seek, to: last);
      later(5);
      expect(jumped(_middle, last), isNull);
      later(200);
      const keyframe = Duration(minutes: 39, seconds: 55);
      expect(jumped(keyframe, last), isNull);
    });

    test('two seeks that mpv makes one of hide no later press', () {
      remote.metadata = _film(hasNext: true);
      asked(MpvAsk.seek, to: _middle);
      asked(MpvAsk.seek, to: _middle);
      later(300);
      expect(jumped(Duration.zero, _middle), isNull);
      later(5000);
      const from = Duration(minutes: 20, seconds: 5);
      expect(jumped(from, _length, isAtEnd: true), (
        command: next,
        goBackTo: from,
      ));
    });

    test('a seek that is asked for and answered is still one', () {
      asked(MpvAsk.seek, to: _middle);
      later(3000);
      answered(MpvAsk.seek);
      later(3);
      expect(jumped(Duration.zero, _middle), isNull);
      later(3000);
      const from = Duration(minutes: 5);
      expect(jumped(from, _middle), seekTo(_middle));
    });

    test('a seek of ours that is read late is no press', () {
      // The computer is busy, and the film plays on before anybody looks.
      remote.metadata = _film(hasNext: true, hasPrevious: true);
      asked(MpvAsk.seek, to: Duration.zero);
      later(900);
      expect(jumped(_middle, const Duration(milliseconds: 400)), isNull);
      later(3000);
      asked(MpvAsk.seek, to: _length - const Duration(seconds: 4));
      later(900);
      expect(
        jumped(_middle, _length - const Duration(milliseconds: 2900)),
        isNull,
      );
      // One that never began explains nothing much later.
      asked(MpvAsk.seek, to: const Duration(minutes: 7));
      later(3000);
      expect(pressNext(_middle), (command: next, goBackTo: _middle));
      const to = Duration(minutes: 6, seconds: 55);
      expect(jumped(_middle, to), seekTo(to));
    });

    test('two seeks of ours that are read at once are no press', () {
      remote.metadata = _film(hasNext: true);
      const last = Duration(minutes: 39, seconds: 59, milliseconds: 900);
      asked(MpvAsk.seek, to: const Duration(minutes: 38));
      asked(MpvAsk.seek, to: last);
      later(5);
      expect(jumped(_middle, last), isNull);
      expect(jumped(_middle, last), isNull);
    });

    test('nor is what mpv makes of it right behind it', () {
      asked(MpvAsk.seek, to: _middle);
      expect(jumped(Duration.zero, _middle), isNull);
      later(20);
      expect(jumped(_middle, const Duration(minutes: 21)), isNull);
    });

    test('Next in the overlay is no end of the film', () {
      remote.metadata = _film(hasNext: true);
      expect(pressNext(_middle), (command: next, goBackTo: _middle));
      expect(pressNext(Duration.zero), (
        command: next,
        goBackTo: Duration.zero,
      ));
      // Where mpv stands when it has landed there already.
      final landed = _length - const Duration(milliseconds: 65);
      expect(jumped(_middle, landed, isAtEnd: true), (
        command: next,
        goBackTo: _middle,
      ));
    });

    test('a seek that the server refuses is no press of Next', () {
      // mpv finds nothing there, and goes on to the end by itself.
      remote.metadata = _film(hasNext: true, hasPrevious: true);
      const to = Duration(minutes: 30);
      asked(MpvAsk.seek, to: to);
      later(5);
      expect(jumped(_middle, to), isNull);
      later(7000);
      expect(jumped(to, _length, isAtEnd: true), isNull);

      // All at once, so that nobody saw it pass the place.
      later(7000);
      asked(MpvAsk.seek, to: to);
      later(40);
      expect(jumped(_middle, _length, isAtEnd: true), isNull);

      // A drag in the overlay.
      later(7000);
      expect(jumped(_middle, to), seekTo(to));
      later(7000);
      expect(jumped(to, _length, isAtEnd: true), isNull);
    });

    test('nor is a start in the middle that the server refuses', () {
      remote.metadata = _film(hasNext: true);
      for (final isReadLate in [false, true]) {
        asked(MpvAsk.load, to: _middle);
        remote.fileStarted();
        later(7000);
        if (!isReadLate) expect(jumped(Duration.zero, _middle), isNull);
        final from = isReadLate ? Duration.zero : _middle;
        expect(jumped(from, _length, isAtEnd: true), isNull);
      }
    });

    test('Previous goes back from anywhere in the film', () {
      remote.metadata = _film(hasPrevious: true);
      for (final from in [
        const Duration(milliseconds: 550),
        const Duration(seconds: 3),
        const Duration(seconds: 7),
        _middle,
        _length,
      ]) {
        expect(pressPrevious(from), (command: previous, goBackTo: from));
      }
    });

    test('Previous that is read late is no start from the beginning', () {
      // The computer is busy, and the film plays on before anybody looks.
      remote.metadata = _film(hasNext: true, hasPrevious: true);
      const late = Duration(milliseconds: 1400);
      expect(jumped(_middle, late), (command: previous, goBackTo: _middle));
      const back = Duration(seconds: 3);
      expect(jumped(_middle, back), seekTo(back));
      const from = Duration(milliseconds: 900);
      const ahead = Duration(milliseconds: 1900);
      expect(jumped(from, ahead), seekTo(ahead));
    });

    test('Next without a next only goes back', () {
      remote.metadata = _film(hasPrevious: true);
      expect(pressNext(_middle), (command: null, goBackTo: _middle));
    });

    test('Next in the first moments lands on a made-up chapter', () {
      remote.metadata = _film(hasNext: true, hasPrevious: true);
      expect(jumped(Duration.zero, const Duration(milliseconds: 250)), (
        command: next,
        goBackTo: Duration.zero,
      ));
      // However close it is.
      for (final (at, chapter) in [
        (100, 250),
        (260, 500),
        (310, 500),
        (490, 500),
      ]) {
        final from = Duration(milliseconds: at);
        expect(jumped(from, Duration(milliseconds: chapter)), (
          command: next,
          goBackTo: from,
        ));
      }
    });

    test('at the end of a film the end is an end', () {
      remote.metadata = _film(hasNext: true);
      expect(pressNext(_length - const Duration(seconds: 2)), isNull);
      expect(pressNext(_length), isNull);
      // Before the last seconds it is still Next, and a drag back is a seek.
      final from = _length - const Duration(seconds: 4);
      expect(pressNext(from), (command: next, goBackTo: from));
      expect(jumped(_length, _middle), seekTo(_middle));
    });

    test('without made-up chapters a drag to the end is a seek', () {
      expect(jumped(_middle, _length), seekTo(_length));
    });

    test('a drag to the very start is no press of Previous', () {
      remote.metadata = _film(hasNext: true, hasPrevious: true);
      expect(jumped(_middle, Duration.zero), seekTo(Duration.zero));
      const landed = Duration(milliseconds: 90);
      expect(jumped(_middle, landed), seekTo(landed));
    });

    test('without a previous a drag close to the start is a seek', () {
      remote.metadata = _film(hasNext: true);
      const to = Duration(milliseconds: 300);
      expect(jumped(_middle, to), seekTo(to));
    });

    test('a picture that mpv draws anew is no press', () {
      remote.metadata = _film(hasNext: true, hasPrevious: true);
      const jitter = Duration(milliseconds: 60);
      for (final at in [
        const Duration(milliseconds: 250),
        const Duration(milliseconds: 520),
        _middle,
        _length,
      ]) {
        expect(jumped(at + jitter, at), isNull);
        expect(jumped(at, at + jitter), isNull);
      }
    });

    test('a second press while the film goes back counts, too', () {
      remote.metadata = _film(hasNext: true, hasPrevious: true);
      expect(pressNext(_middle)?.command, next);
      asked(MpvAsk.seek, to: _middle);
      later(1);
      expect(jumped(_length, _middle), isNull);
      later(150);
      expect(pressNext(_middle), (command: next, goBackTo: _middle));
      asked(MpvAsk.seek, to: _middle);
      later(1);
      expect(jumped(_length, _middle), isNull);
      later(150);
      expect(pressPrevious(_middle), (command: previous, goBackTo: _middle));
    });

    test('a press that overtakes a seek of ours goes back to its place', () {
      // mpv keeps only the last of the seeks that wait.
      remote.metadata = _film(hasPrevious: true);
      asked(MpvAsk.seek, to: const Duration(minutes: 5));
      asked(MpvAsk.seek, to: _middle);
      later(20);
      const from = Duration(minutes: 1);
      expect(pressNext(from), (command: null, goBackTo: _middle));
      // Pressed again on a slow server, where the film is still on its way.
      asked(MpvAsk.seek, to: _middle);
      later(200);
      expect(pressNext(_length), (command: null, goBackTo: _middle));
      asked(MpvAsk.seek, to: _middle);
      later(200);
      expect(pressPrevious(_length), (command: previous, goBackTo: _middle));
      asked(MpvAsk.seek, to: _middle);
      later(200);
      expect(jumped(const Duration(milliseconds: 500), _middle), isNull);
      later(100);
      expect(pressNext(_middle), (command: null, goBackTo: _middle));
    });

    test('a keyframe on a made-up chapter is no press', () {
      remote.metadata = _film(hasNext: true, hasPrevious: true);
      // The viewer drags the app's own bar, and mpv lands before the place. The
      // next one is asked for already.
      const last = Duration(minutes: 39, seconds: 59, milliseconds: 900);
      const keyframe = Duration(milliseconds: 520);
      asked(MpvAsk.seek, to: const Duration(seconds: 4));
      asked(MpvAsk.seek, to: last);
      later(40);
      expect(jumped(_middle, keyframe), isNull);
      expect(jumped(keyframe, last), isNull);
    });

    test('a film that loads jumps to its start by itself', () {
      remote.metadata = _film(hasNext: true);
      const start = Duration(minutes: 12);
      asked(MpvAsk.load, to: start);
      remote.fileStarted();
      later(9000);
      expect(jumped(Duration.zero, start), isNull);
      later(1000);
      expect(jumped(start, _middle), seekTo(_middle));

      // Also when it plays on before anybody looks.
      asked(MpvAsk.load, to: start);
      remote.fileStarted();
      later(9000);
      const late = Duration(minutes: 12, milliseconds: 900);
      expect(jumped(Duration.zero, late), isNull);
    });

    test('Next counts also in the next film, of the very same length', () {
      remote.metadata = _film(hasNext: true);
      for (var film = 0; film < 2; film++) {
        asked(MpvAsk.load);
        remote.fileStarted();
        later(1000);
        expect(pressNext(Duration.zero)?.command, next);
      }
    });

    test('a seek in the film before explains nothing in this one', () {
      asked(MpvAsk.seek, to: _middle);
      asked(MpvAsk.load);
      remote.fileStarted();
      later(1000);
      expect(jumped(Duration.zero, _middle), seekTo(_middle));
    });

    test('a frame step back is ours', () {
      asked(MpvAsk.frameStep);
      later(5);
      expect(
        jumped(_middle, _middle - const Duration(milliseconds: 800)),
        isNull,
      );
    });

    test('on a live stream Next counts close to the end, too', () {
      remote.metadata = _film(hasNext: true);
      const from = Duration(milliseconds: 48458);
      const end = Duration(milliseconds: 50125);
      expect(jumped(from, end, length: end, isLive: true), (
        command: next,
        goBackTo: from,
      ));
      // The end had moved on since the engine last looked.
      const behind = Duration(seconds: 40);
      const known = Duration(seconds: 50);
      expect(jumped(behind, end, length: known, isLive: true), (
        command: next,
        goBackTo: behind,
      ));
      // A drag that stops short of it is a seek.
      const to = Duration(seconds: 48);
      expect(jumped(behind, to, length: end, isLive: true), seekTo(to));
    });

    test('a stream without a length has no made-up chapters, and no end', () {
      remote.metadata = _film(hasNext: true, hasPrevious: true);
      const to = Duration(milliseconds: 500);
      expect(jumped(_middle, to, length: Duration.zero), seekTo(to));
      expect(jumped(to, _middle, length: Duration.zero), seekTo(_middle));
    });
  });
}
