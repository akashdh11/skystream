// The subtitles that the app draws over the film: when a line is there, where it
// stands, and what it looks like.
import 'dart:convert' show utf8;

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/domain/side_car_subtitles.dart';
import 'package:skystream/features/player/domain/subtitle_style.dart'
    show LinesRoom;
import 'package:skystream/features/player/presentation/screen/player_subtitles.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';

import '../../../support/app_golden.dart';
import '../../../support/builds.dart';

/// An engine that leaves the lines of a film's own tracks to the app.
final _drawsNone = FakePlayerEngine.everything.copyWith(
  rendersTextSubtitles: false,
);

const _file = '''
1
00:00:05,000 --> 00:00:08,000
First

2
00:00:08,000 --> 00:00:10,000
Second

3
00:00:20,000 --> 00:00:26,000
Early

4
00:00:22,000 --> 00:00:24,000
Late

5
00:00:30,000 --> 00:00:32,000
{\\an8}Up top
''';

class _Stage {
  _Stage([EngineCapabilities capabilities = FakePlayerEngine.everything])
    : engine = FakePlayerEngine(capabilities: capabilities) {
    debugMonotonicMicros = 0;
    addTearDown(() => debugMonotonicMicros = null);
    addTearDown(files.dispose);
    addTearDown(playback.dispose);
  }

  final FakePlayerEngine engine;
  late final PlaybackNotifier playback = PlaybackNotifier(engine);
  final SideCarSubtitles files = SideCarSubtitles(
    fetch: (_, _) async => utf8.encode(_file),
  );
  final ValueNotifier<PlayerSettings> settings = ValueNotifier(
    const PlayerSettings(),
  );

  /// What the bars cover, above and below.
  final ValueNotifier<(double, double)> bars = ValueNotifier((0, 0));

  /// What the discs leave the lines while they are up.
  LinesRoom? between;

  /// What the panel covers.
  final ValueNotifier<EdgeInsets> covered = ValueNotifier(EdgeInsets.zero);

  Future<void> putFileOn() async {
    final [file] = files.replaceSourceTracks([
      (
        url: Uri.parse('https://a.test/en.srt'),
        label: null,
        language: null,
        headersFor: null,
      ),
    ]);
    await files.select(file);
  }

  /// The engine says where the film is.
  void at(int ms, {bool playing = false}) => engine.emit(
    PlayerSnapshot(
      state: PlaybackState.ready,
      paused: !playing,
      duration: const Duration(minutes: 1),
      isSeekable: true,
      clock: PlaybackClock(
        anchor: Duration(milliseconds: ms),
        anchorMicros: debugMonotonicMicros!,
        playing: playing,
      ),
    ),
  );

  Future<void> pump(
    WidgetTester tester, {
    FormFactorPreset preset = FormFactorPreset.phoneLandscape,
    bool reduceMotion = false,
    bool weak = false,
  }) async {
    await pumpAppScreen(
      tester,
      ListenableBuilder(
        listenable: Listenable.merge([settings, bars, covered]),
        builder: (context, _) => PlayerSubtitles(
          device: preset.device,
          weak: weak,
          playback: playback,
          files: files,
          settings: settings.value,
          covered: covered.value,
          topInset: bars.value.$1,
          bottomInset: bars.value.$2,
          between: between,
        ),
      ),
      preset: preset,
      reduceMotion: reduceMotion,
    );
    await tester.pump();
  }

  /// Lets the film go on for [time], and says which lines each frame showed.
  Future<List<String>> run(WidgetTester tester, Duration time) async {
    const step = Duration(milliseconds: 10);
    final seen = <String>[];
    for (var gone = Duration.zero; gone < time; gone += step) {
      debugMonotonicMicros = debugMonotonicMicros! + step.inMicroseconds;
      await tester.pump(step);
      seen.add(shown(tester).join('+'));
    }
    return seen;
  }

  void lines(List<TextCue> cues, {List<TextCue> second = const []}) =>
      engine.send(CuesChanged(cues, secondaryCues: second));
}

TextCue _cue(String text, [CuePlacement placement = CuePlacement.bottom]) =>
    TextCue([CueSpan(text)], placement: placement);

/// The lines on the screen, from the top down.
List<String> shown(WidgetTester tester) => ([
  for (final line in tester.elementList(find.byType(SubtitleLine)))
    (
      (line.renderObject! as RenderBox).localToGlobal(Offset.zero).dy,
      (line.widget as SubtitleLine).cue.text,
    ),
]..sort((a, b) => a.$1.compareTo(b.$1))).map((line) => line.$2).toList();

/// The letters of [text], over their outline.
Finder _letters(String text) => find.text(text).last;

TextStyle _styleOf(WidgetTester tester, String text) =>
    tester.widget<Text>(_letters(text)).textSpan!.style!;

Rect _line(WidgetTester tester, String text) => tester.getRect(
  find.byWidgetPredicate((w) => w is SubtitleLine && w.cue.text == text),
);

void main() {
  setUpAll(loadAppTestFonts);

  group('A file’s line', () {
    testWidgets('is there for its time, and the next one follows without an '
        'empty frame', (tester) async {
      final stage = _Stage();
      await stage.putFileOn();
      stage.at(4900, playing: true);
      await stage.pump(tester);
      final seen = await stage.run(tester, const Duration(milliseconds: 5300));
      expect(seen.first, isEmpty);
      expect(seen.last, isEmpty);
      final lines = [
        for (final (i, text) in seen.indexed)
          if (i == 0 || text != seen[i - 1]) text,
      ];
      expect(lines, ['', 'First', 'Second', '']);
      expect(seen.where((text) => text == 'First').length, closeTo(300, 2));
      stage.at(10200);
      await tester.pump();
    });

    testWidgets('comes later by the delay, and stands still with the film', (
      tester,
    ) async {
      final stage = _Stage();
      await stage.putFileOn();
      stage.at(5500);
      await stage.pump(tester);
      expect(shown(tester), ['First']);
      await stage.playback.setDelays(subtitles: const Duration(seconds: 1));
      await tester.pump();
      expect(shown(tester), isEmpty);
      await stage.run(tester, const Duration(seconds: 1));
      expect(shown(tester), isEmpty);
      stage.at(6100);
      await tester.pump();
      await tester.pump();
      expect(shown(tester), ['First']);
    });

    testWidgets(
      'costs nothing while it stays, however often the engine reports',
      (tester) async {
        final stage = _Stage();
        await stage.putFileOn();
        stage.at(5100, playing: true);
        await stage.pump(tester);
        final built = await builtBy(tester, () async {
          for (var i = 1; i <= 8; i++) {
            await stage.run(tester, const Duration(milliseconds: 250));
            stage.at(5100 + i * 250, playing: true);
            await tester.pump();
          }
        });
        expect(built, isEmpty);
        stage.at(7200);
        await tester.pump();
      },
    );

    testWidgets('shares the screen: the one that came first keeps its place', (
      tester,
    ) async {
      final stage = _Stage();
      await stage.putFileOn();
      stage.at(21000);
      await stage.pump(tester);
      final alone = _line(tester, 'Early');
      stage.at(23000);
      await tester.pump();
      await tester.pump();
      expect(shown(tester), ['Late', 'Early']);
      expect(_line(tester, 'Early'), alone);
    });
  });

  testWidgets('the engine’s lines show as they come, a file hides them, and an '
      'engine that draws its own sends none', (tester) async {
    final stage = _Stage(_drawsNone);
    stage.at(5500);
    await stage.pump(tester);
    stage.lines([_cue('From the film')]);
    await tester.pump();
    await tester.pump();
    expect(shown(tester), ['From the film']);
    await stage.putFileOn();
    await tester.pump();
    expect(shown(tester), ['First']);
    await stage.files.select(null);
    await tester.pump();
    expect(shown(tester), ['From the film']);
    stage.lines(const []);
    await tester.pump();
    await tester.pump();
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('a second subtitle stands at the top, whichever of the two is '
      'there, and goes with the film', (tester) async {
    final stage = _Stage(_drawsNone);
    stage.at(5500);
    await stage.pump(tester);
    Future<void> say(List<TextCue> first, List<TextCue> second) async {
      stage.lines(first, second: second);
      await tester.pump();
      await tester.pump();
    }

    final height =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    await say([_cue('Hello')], [_cue('Namaste')]);
    expect(shown(tester), ['Namaste', 'Hello']);
    final (above, below) = (_line(tester, 'Namaste'), _line(tester, 'Hello'));
    expect(above.bottom, lessThan(height / 3));
    expect(below.top, greaterThan(height / 2));

    await say([], [_cue('Namaste')]);
    expect(shown(tester), ['Namaste']);
    expect(_line(tester, 'Namaste'), above);
    await say([_cue('Hello')], []);
    expect(shown(tester), ['Hello']);
    expect(_line(tester, 'Hello'), below);

    // Beside a file too, which stands in for the first.
    await stage.putFileOn();
    await say([_cue('Hello')], [_cue('Namaste')]);
    expect(shown(tester), ['Namaste', 'First']);

    stage.engine.emit(
      const PlayerSnapshot(state: PlaybackState.opening, paused: true),
    );
    await tester.pump();
    await tester.pump();
    expect(shown(tester), isNot(contains('Namaste')));
  });

  group('Its place', () {
    testWidgets('is the one its maker gave it, and the setting lifts those at '
        'the bottom alone', (tester) async {
      final stage = _Stage(_drawsNone);
      await stage.pump(tester);
      stage.lines([
        _cue('low'),
        _cue('middle', CuePlacement.middle),
        _cue('high', CuePlacement.top),
      ]);
      await tester.pump();
      await tester.pump();
      expect(shown(tester), ['high', 'middle', 'low']);
      final before = {
        for (final text in shown(tester)) text: _line(tester, text),
      };
      stage.settings.value = const PlayerSettings(subtitleRaise: 0.2);
      await tester.pumpAndSettle();
      final height =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      expect(_line(tester, 'high'), before['high']);
      expect(_line(tester, 'middle'), before['middle']);
      expect(
        before['low']!.bottom - _line(tester, 'low').bottom,
        moreOrLessEquals(height * .2, epsilon: .5),
      );
    });

    testWidgets('makes room for the bars, and one that is clear of them '
        'stays', (tester) async {
      final stage = _Stage(_drawsNone);
      await stage.pump(tester);
      final height =
          tester.view.physicalSize.height / tester.view.devicePixelRatio;
      stage.lines([_cue('low'), _cue('high', CuePlacement.top)]);
      await tester.pump();
      await tester.pump();
      final before = _line(tester, 'low');
      stage.bars.value = (50, 60);
      await tester.pumpAndSettle();
      expect(_line(tester, 'low').bottom, lessThan(height - 60));
      expect(_line(tester, 'high').top, greaterThan(50));
      stage.bars.value = (0, 0);
      await tester.pumpAndSettle();
      expect(_line(tester, 'low'), before);

      stage.settings.value = const PlayerSettings(subtitleRaise: 0.5);
      await tester.pumpAndSettle();
      final lifted = _line(tester, 'low');
      stage.bars.value = (50, 60);
      await tester.pumpAndSettle();
      expect(_line(tester, 'low'), lifted);
    });

    testWidgets('is under the discs while those are up, at the largest size '
        'and raised to the middle, and the one at the top is over them', (
      tester,
    ) async {
      const window = Size(844, 390);
      const metrics = PlayerMetrics(device: DeviceClass.phone, window: window);
      // Two lines of 42 letters, as long as a film's are.
      const full =
          'I never thought that we would see that day\n'
          'when all of them came back from the river.';
      final stage = _Stage(_drawsNone);
      stage.settings.value = const PlayerSettings(
        subtitleSize: 80,
        subtitleRaise: .5,
      );
      await stage.pump(tester);
      stage.lines([_cue(full), _cue('$full ', CuePlacement.top)]);
      await tester.pump();
      await tester.pump();
      final before = _line(tester, full);
      final large = _styleOf(tester, full).fontSize!;
      expect(before.overlaps(metrics.playDisc), isTrue);

      stage.between = metrics.linesRoom;
      stage.bars.value = (
        metrics.titleBand.bottom,
        window.height - metrics.seekTarget.top,
      );
      await tester.pumpAndSettle();
      final under = _line(tester, full);
      expect(metrics.clearsDiscs(under), isTrue);
      expect(under.top, greaterThan(metrics.playDisc.bottom));
      expect(
        under.bottom,
        lessThan(metrics.seekTrack.center.dy - metrics.thumb.height / 2),
      );
      // Each of the two is one line still: no smaller than it has to be.
      expect(
        under.height,
        greaterThan((metrics.linesRoom!.high - metrics.linesRoom!.low) * .95),
      );
      expect(metrics.clearsDiscs(_line(tester, '$full ')), isTrue);

      stage.between = null;
      stage.bars.value = (0, 0);
      await tester.pumpAndSettle();
      expect(_line(tester, full), before);
      expect(_styleOf(tester, full).fontSize, large);
    });

    testWidgets('is under them beside the card of the next episode as well, '
        'where it has more rows, and as large as ever once they go', (
      tester,
    ) async {
      const window = Size(844, 390);
      const metrics = PlayerMetrics(device: DeviceClass.phone, window: window);
      const long =
          'Nobody on the quay had seen the ferry go, and the lamp was still '
          'burning 35';
      final stage = _Stage(_drawsNone);
      stage.settings.value = const PlayerSettings(subtitleSize: 40);
      stage.covered.value = const EdgeInsets.only(right: 278);
      await stage.pump(tester);
      stage.lines([_cue(long)]);
      await tester.pump();
      await tester.pump();
      final before = _line(tester, long);
      final large = _styleOf(tester, long).fontSize!;

      stage.between = metrics.linesRoom;
      stage.bars.value = (0, window.height - metrics.seekTarget.top);
      await tester.pumpAndSettle();
      final under = _line(tester, long);
      final size = _styleOf(tester, long).fontSize!;
      // The gap to them is reckoned, and each row is drawn in whole pixels.
      expect(
        under.top,
        greaterThan(metrics.playDisc.bottom + metrics.discGap - 1),
      );
      expect(under.right, lessThan(window.width - 278));
      expect(under.height, greaterThan(2 * 1.2 * size));
      expect(size, inExclusiveRange(11, large));

      stage.between = null;
      stage.bars.value = (0, 0);
      await tester.pumpAndSettle();
      expect(_line(tester, long), before);
      expect(_styleOf(tester, long).fontSize, large);
    });

    testWidgets('stands beside the panel, as large as ever', (tester) async {
      final stage = _Stage(_drawsNone);
      await stage.pump(tester, preset: FormFactorPreset.tv);
      final window = tester.view.physicalSize / tester.view.devicePixelRatio;
      stage.lines([_cue('low'), _cue('high', CuePlacement.top)]);
      await tester.pump();
      await tester.pump();
      final before = _line(tester, 'low');
      expect(before.center.dx, moreOrLessEquals(window.width / 2, epsilon: 1));
      stage.covered.value = const EdgeInsets.only(right: 400);
      await tester.pumpAndSettle();
      final beside = _line(tester, 'low');
      expect(beside.size, within(distance: 0.01, from: before.size));
      expect(beside.bottom, moreOrLessEquals(before.bottom));
      expect(
        beside.center.dx,
        moreOrLessEquals((window.width - 400) / 2, epsilon: 1),
      );
      stage.covered.value = const EdgeInsets.only(bottom: 300);
      await tester.pumpAndSettle();
      final above = _line(tester, 'low');
      expect(above.size, within(distance: 0.01, from: before.size));
      expect(above.bottom, moreOrLessEquals(before.bottom - 300));
    });

    testWidgets('slides as the bars come, and changes at once where they '
        'do', (tester) async {
      for (final (preset, reduceMotion, weak, slides) in [
        (FormFactorPreset.phoneLandscape, false, false, true),
        (FormFactorPreset.phoneLandscape, true, false, false),
        (FormFactorPreset.phoneLandscape, false, true, true),
        (FormFactorPreset.tv, false, false, false),
      ]) {
        final stage = _Stage(_drawsNone);
        await stage.pump(
          tester,
          preset: preset,
          reduceMotion: reduceMotion,
          weak: weak,
        );
        stage.lines([_cue('low')]);
        await tester.pump();
        await tester.pump();
        final before = _line(tester, 'low');
        stage.bars.value = (0, 100);
        await tester.pump();
        final first = _line(tester, 'low');
        await tester.pumpAndSettle();
        final last = _line(tester, 'low');
        expect(last.bottom, lessThan(before.bottom - 50));
        expect(first, slides ? before : last, reason: '$preset, weak: $weak');
      }
    });

    testWidgets(
      'is the engine’s to change for the lines it draws itself, and it '
      'is told once',
      (tester) async {
        final stage = _Stage();
        await stage.pump(tester);
        final height =
            tester.view.physicalSize.height / tester.view.devicePixelRatio;
        Iterable<String> told() =>
            stage.engine.calls.where((call) => call.startsWith('insets:'));
        expect(told(), isEmpty);
        stage.bars.value = (0, height / 4);
        await tester.pump();
        stage.at(1000);
        await tester.pump();
        stage.bars.value = (0, 0);
        await tester.pump();
        expect(told(), ['insets:0.25', 'insets:0.0']);

        // The panel stands beside them, or they end above it already.
        final width =
            tester.view.physicalSize.width / tester.view.devicePixelRatio;
        stage.engine.calls.clear();
        stage.covered.value = EdgeInsets.only(right: width / 2);
        await tester.pump();
        stage.covered.value = EdgeInsets.only(left: width / 4);
        await tester.pump();
        stage.covered.value = EdgeInsets.only(bottom: height / 2);
        await tester.pump();
        expect(told(), [
          'insets:0.0:0.0:0.5',
          'insets:0.0:0.25:0.0',
          'insets:0.0',
        ]);

        final other = _Stage(_drawsNone);
        await other.pump(tester);
        other.bars.value = (0, 100);
        other.covered.value = EdgeInsets.only(right: width / 2);
        await tester.pump();
        expect(other.engine.calls, isEmpty);
      },
    );
  });

  group('It looks', () {
    testWidgets('as its maker styled it, within what the person chose', (
      tester,
    ) async {
      final stage = _Stage(_drawsNone);
      stage.settings.value = const PlayerSettings(
        subtitleColor: 0xFFFFEB3B,
        subtitleTextOpacity: .5,
      );
      await stage.pump(tester);
      stage.lines([
        const TextCue([
          CueSpan('plain '),
          CueSpan('slanted ', italic: true),
          CueSpan('heavy ', bold: true),
          CueSpan('red', textArgb: 0xFFFF0000, underline: true),
        ]),
      ]);
      await tester.pump();
      await tester.pump();
      const text = 'plain slanted heavy red';
      final look = _styleOf(tester, text);
      expect(look.color!.a, closeTo(.5, .01));
      expect(look.color!.withValues(alpha: 1), const Color(0xFFFFEB3B));
      final spans = (tester.widget<Text>(_letters(text)).textSpan! as TextSpan)
          .children!
          .cast<TextSpan>();
      expect(spans[0].style!.color, isNull);
      expect(spans[1].style!.fontStyle, FontStyle.italic);
      expect(
        spans[2].style!.fontWeight!.value,
        greaterThan(look.fontWeight!.value),
      );
      expect(spans[3].style!.color!.r, 1);
      expect(spans[3].style!.color!.a, closeTo(.5, .01));
      expect(spans[3].style!.decoration, TextDecoration.underline);
    });

    testWidgets('as large as the setting says, whatever the system’s text size '
        'is', (tester) async {
      final stage = _Stage(_drawsNone);
      await stage.pump(tester);
      stage.lines([_cue('Hello')]);
      await tester.pump();
      await tester.pump();
      final before = _line(tester, 'Hello');
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(_line(tester, 'Hello'), before);
      stage.settings.value = const PlayerSettings(subtitleSize: 44);
      await tester.pumpAndSettle();
      expect(
        _line(tester, 'Hello').height,
        moreOrLessEquals(before.height * 2, epsilon: 1),
      );
    });

    testWidgets('right to left where the words are', (tester) async {
      final stage = _Stage(_drawsNone);
      await stage.pump(tester);
      const arabic = 'مرحبا، كيف حالك؟';
      stage.lines([_cue('Hello?'), _cue(arabic)]);
      await tester.pump();
      await tester.pump();
      TextDirection of(String text) => tester
          .renderObject<RenderParagraph>(
            find.descendant(
              of: _letters(text),
              matching: find.byType(RichText),
            ),
          )
          .textDirection;
      expect(of(arabic), TextDirection.rtl);
      expect(of('Hello?'), TextDirection.ltr);
    });

    testWidgets('whole with 200 characters, between the sides', (tester) async {
      final text = List.filled(40, 'word').join(' ').padRight(200, '.');
      for (final preset in FormFactorPreset.values) {
        final stage = _Stage(_drawsNone);
        await stage.pump(tester, preset: preset);
        stage.lines([_cue(text)]);
        await tester.pump();
        await tester.pump();
        final window = tester.view.physicalSize / tester.view.devicePixelRatio;
        final line = _line(tester, text);
        expect(line.left, greaterThanOrEqualTo(window.width * .05 - .1));
        expect(line.right, lessThanOrEqualTo(window.width * .95 + .1));
        expect(line.top, greaterThan(0), reason: '$preset');
        expect(line.bottom, lessThan(window.height));
      }
    });
  });
}
