import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'engine_harness.dart';
import 'made_up_disk.dart';

/// The rules of the port's README that hold for every method alike: 7, 8, 12, 13
/// and 14, so that no later change breaks one silently. Of the table for rule 8
/// `setSubtitleEncoding` and what ends with the next `open` have their cases in
/// `engine_tracks_test`, and `setMediaMetadata` in `engine_controls_test`. The
/// other rules are tested where the engine keeps them.
void main() {
  group('a slow mpv:', () => ruleTests(isQuick: false));
  group('a quick mpv:', () => ruleTests(isQuick: true));
}

const film = 'https://a.test/film.mkv';
const next = 'https://a.test/next.mkv';

typedef Call = Future<Object?> Function(PlayerEngine engine);

/// What lasts until it is set again, each with something it isn't by itself.
final settings = <String, Call>{
  'configure': (engine) => engine.configure(
    const EngineOptions(
      decoderMode: DecoderMode.swPlusHw,
      toneMapping: ToneMapping.hable,
      deinterlace: DeinterlaceMode.on,
      compressor: AudioCompressor(),
    ),
  ),
  'setRate': (engine) => engine.setRate(1.5),
  'setVolume': (engine) => engine.setVolume(0.5),
  'setDelays': (engine) => engine.setDelays(
    audio: const Duration(milliseconds: 100),
    subtitles: const Duration(milliseconds: 200),
  ),
  'setSubtitleStyle': (engine) =>
      engine.setSubtitleStyle(const SubtitleStyle(fontScale: 1.5)),
  'setSubtitleInsets': (engine) =>
      engine.setSubtitleInsets(bottomFraction: 0.2),
  'setVideoFit': (engine) => engine.setVideoFit(VideoFit.crop),
  'setVideoTransform': (engine) => engine.setVideoTransform(scale: 2),
};

/// What this engine has no support for, or not that much.
final unsupported = <String, Call>{
  'setRate, too slow': (engine) => engine.setRate(0.2),
  'setRate, too fast': (engine) => engine.setRate(4.1),
  'setVolume, too loud': (engine) => engine.setVolume(2.1),
  'enterPictureInPicture': (engine) => engine.enterPictureInPicture(),
  'setAutoPip': (engine) => engine.setAutoPip(true),
  'setBackgroundPlayback': (engine) => engine.setBackgroundPlayback(true),
};

/// What does nothing here, and isn't refused.
final idle = <String, Call>{
  'preload': (engine) =>
      engine.preload(sourceOf(next), budget: BufferBudget.test),
  'seekPreview': (engine) => engine.seekPreview(seconds(9), maxWidth: 320),
  'setAutoPip': (engine) => engine.setAutoPip(false),
  'setBackgroundPlayback': (engine) => engine.setBackgroundPlayback(false),
};

/// Every other method but `dispose`.
final others = <String, Call>{
  'capabilitiesFor': (engine) => engine.capabilitiesFor(sourceOf(film)),
  'pause': (engine) => engine.pause(),
  'play': (engine) => engine.play(),
  'seekTo': (engine) => engine.seekTo(seconds(60)),
  'setScrubbing': (engine) => engine.setScrubbing(true),
  'seekToLiveEdge': (engine) => engine.seekToLiveEdge(),
  'frameStep': (engine) => engine.frameStep(),
  'selectTrack': (engine) =>
      engine.selectTrack(const TrackRef.off(TrackType.text)),
  'selectSecondarySubtitle': (engine) => engine.selectSecondarySubtitle(null),
  'addSubtitle': (engine) =>
      engine.addSubtitle(ExternalSubtitle(uri: Uri.file('/subs/film.srt'))),
  'setSubtitleEncoding': (engine) => engine.setSubtitleEncoding('cp1251'),
  'setMediaMetadata': (engine) =>
      engine.setMediaMetadata(const MediaMetadata(title: 'A film')),
  'stats': (engine) => engine.stats(),
  'open': (engine) => engine.open(sourceOf(next), budget: BufferBudget.test),
  'stop': (engine) => engine.stop(),
};

final all = {...settings, ...idle, ...others};

void ruleTests({required bool isQuick}) {
  void withFilm(
    void Function(EngineUnderTest it) body, {
    MpvPlatform platform = MpvPlatform.macos,
  }) {
    final disk = MadeUpDisk()..files['/subs/film.srt'] = const [];
    IOOverrides.runWithIOOverrides(
      () => EngineUnderTest.run(
        isQuick: isQuick,
        platform: platform,
        (it) => body(it..play(film)),
      ),
      disk,
    );
  }

  /// What comes of each of [calls], made one after the other: null for one that
  /// is done, an error, or nothing yet.
  Map<String, Object?> outcomes(EngineUnderTest it, Map<String, Call> calls) {
    final outcomes = <String, Object?>{};
    for (final MapEntry(key: name, value: call) in calls.entries) {
      it.ask(
        (engine) => call(engine).then(
          (_) => outcomes[name] = null,
          onError: (Object error) => outcomes[name] = error,
        ),
      );
    }
    return outcomes;
  }

  group('rule 7:', () {
    test('what is not supported throws before anything waits', () {
      EngineUnderTest.run(isQuick: isQuick, (it) {
        // An open that waits for mpv.
        it.open(film);
        final asked = [...it.fake.requests];
        expect(outcomes(it, unsupported), {
          for (final name in unsupported.keys) name: isUnsupportedError,
        });
        expect(it.fake.requests, asked);
      });
    });

    test('the rest is for mpv, or does nothing', () {
      withFilm((it) {
        final asked = [...it.fake.requests];
        expect(outcomes(it, idle), {for (final name in idle.keys) name: null});
        expect(it.fake.requests, asked);
      });
    });
  });

  group('rule 8: until it is set again lasts', () {
    for (final MapEntry(key: name, value: call) in settings.entries) {
      test(name, () {
        EngineUnderTest.run(isQuick: isQuick, (it) {
          Map<String, Object> told() => Map.fromEntries([
            for (final (name, value) in it.fake.sets) MapEntry(name, value),
          ]);

          it.ask(call);
          final wanted = told();
          expect(wanted, isNotEmpty);
          void expectAll() => expect(told(), containsPairs(wanted));

          it
            ..play(film)
            ..play(next);
          expectAll();

          // Another mpv takes over.
          it
            ..tell((fake) => fake.emit(const MpvShutdown()))
            ..play(film);
          expect(it.fakes, hasLength(2));
          expectAll();
        });
      });
    }
  });

  test('rule 12: after dispose every method throws', () {
    withFilm(platform: MpvPlatform.linux, (it) {
      final open = {'snapshots', 'events', 'input', 'window'};
      it.engine.snapshots.listen(null, onDone: () => open.remove('snapshots'));
      it.engine.events.listen(null, onDone: () => open.remove('events'));
      final osd = it.engine.osd!;
      osd.input.listen(null, onDone: () => open.remove('input'));
      final window = it.engine.window!;
      window.events.listen(null, onDone: () => open.remove('window'));
      it.dispose();

      final calls = {
        ...all,
        ...unsupported,
        'dispose': (PlayerEngine engine) => engine.dispose(),
      };
      expect(outcomes(it, calls), {
        for (final name in calls.keys) name: isStateError,
      });
      expect(open, isEmpty);
      expect(it.windowEvents, isEmpty);

      // These do nothing instead.
      expect(it.engine.buildSurface(_NoContext()), isA<SizedBox>());
      expect(
        outcomes(it, {
          'draw': (_) => osd.draw(1, ''),
          'setTextInput': (_) => osd.setTextInput(true),
          'setPointerAutoHide': (_) => osd.setPointerAutoHide(seconds(3)),
          'setPictureInsets': (_) => osd.setPictureInsets(rightFraction: 0.25),
          'place': (_) => window.place(title: 'A film'),
          'show': (_) => window.show(),
          'hide': (_) => window.hide(),
          'focus': (_) => window.focus(),
          'minimize': (_) => window.minimize(),
          'setMaximized': (_) => window.setMaximized(true),
          'setFullscreen': (_) => window.setFullscreen(true),
          'setStayOnTop': (_) => window.setStayOnTop(true),
          'beginDrag': (_) => window.beginDrag(),
          'frame': (_) => window.frame(),
        }).values,
        everyElement(isNull),
      );
      expect(it.fakes, hasLength(1));
    });
  });

  group('rule 13: no method fails', () {
    /// Everything that all of them ask of mpv.
    Set<String> everything() {
      late final Set<String> names;
      withFilm((it) {
        outcomes(it, all);
        names = {
          for (final request in it.fake.requests) request.split(' ').last,
        };
      });
      expect(names, containsAll(['loadfile', 'stop', 'seek', 'volume']));
      return names;
    }

    void expectDone(EngineUnderTest it, Map<String, Object?> outcomes) {
      it.pass(seconds(60));
      expect(outcomes, {for (final name in all.keys) name: null});
    }

    test('when mpv refuses everything', () {
      final names = everything();
      withFilm((it) {
        it.fake.errors.addAll({for (final name in names) name: -12});
        expectDone(it, outcomes(it, all));
      });
    });

    test('when mpv answers nothing', () {
      final names = everything();
      withFilm((it) {
        names.forEach(it.fake.hold);
        expectDone(it, outcomes(it, all));
      });
    });

    test('when mpv has gone', () {
      withFilm((it) {
        it.tell((fake) => fake.emit(const MpvShutdown()));
        expectDone(it, outcomes(it, all));
      });
    });
  });

  group('rule 14: in the order they were made', () {
    /// What mpv is told when nobody waits for the call before.
    List<Object> told(List<Future<void> Function(PlayerEngine engine)> calls) {
      late final List<Object> told;
      withFilm((it) {
        final asked = it.fake.requests.length;
        final sets = it.fake.sets.length;
        it.ask(
          (engine) => Future.wait([for (final call in calls) call(engine)]),
        );
        final written = it.fake.sets.skip(sets).iterator;
        told = [
          for (final request in it.fake.requests.skip(asked))
            if (request.startsWith('set ') && written.moveNext())
              written.current
            else if (request.startsWith('command '))
              request.substring('command '.length),
        ];
      });
      return told;
    }

    test('the calls for a film are carried out', () {
      expect(
        told([
          (engine) => engine.pause(),
          (engine) => engine.seekTo(seconds(100)),
          (engine) => engine.play(),
          (engine) => engine.frameStep(),
          (engine) => engine.pause(),
        ]),
        [
          ('pause', true),
          'seek',
          ('pause', false),
          'frame-step',
          ('pause', true),
        ],
      );
    });

    test('settings are made', () {
      expect(
        told([
          (engine) => engine.setVolume(0.3),
          (engine) => engine.setRate(2),
          (engine) => engine.setVolume(0.6),
        ]),
        [('volume', 30.0), ('speed', 2.0), ('volume', 60.0)],
      );
    });
  });
}

/// Matches a map that has all of [pairs].
Matcher containsPairs(Map<String, Object> pairs) => allOf([
  for (final MapEntry(:key, :value) in pairs.entries) containsPair(key, value),
]);

class _NoContext extends Fake implements BuildContext {}
