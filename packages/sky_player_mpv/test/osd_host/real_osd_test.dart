@Timeout(Duration(minutes: 2))
library;

import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/sky_player_mpv.dart';
import 'package:sky_player_mpv/src/osd/ass.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import '../engine/real_engine_test.dart' show filmOf, serve;
import '../ffi/real_mpv.dart';
import 'inputs.dart';

// What the app draws and hears in a window, on a real mpv, which shows nothing.
void main() {
  group('the engine on a real mpv', skip: skipWithoutLibmpv, () {
    late MpvClient client;
    late PlayerEngine engine;
    late List<String> inputs;

    setUp(() async {
      final server = await serve({'/film.y4m': filmOf(seconds: 60)});
      engine = MpvPlayerEngine(
        MpvEngineConfig(
          // To the engine this is a Linux, or it would have no window.
          host: const MpvHostInfo(
            platform: MpvPlatform.linux,
            programFolder: '/app',
          ),
          clientFactory: (options) async =>
              client = await startMpv({...options, 'vo': 'null', 'ao': 'null'}),
        ),
      );
      addTearDown(engine.dispose);
      inputs = [];
      engine.osd!.input.listen((input) => inputs.add(words(input)));
      await engine.open(
        RemoteSource(
          uri: server.resolve('/film.y4m'),
          mediaType: MediaType.progressive,
        ),
        budget: BufferBudget.test,
      );
      await waitUntil(
        'it plays',
        () => engine.current.state == PlaybackState.ready,
      );
    });

    /// Does [command], and waits for so many inputs.
    Future<List<String>> after(List<String> command, int count) async {
      inputs.clear();
      await client.command(command);
      await waitUntil('$count of $command', () => inputs.length >= count);
      return [...inputs];
    }

    // mpv goes on without an option it doesn't know, and one with a wrong name or
    // value would go unnoticed.
    test('takes every option but those of what was left out of it', () {
      const lua = {
        'load-scripts',
        'osc',
        'ytdl',
        'load-stats-overlay',
        'load-console',
        'load-commands',
        'load-auto-profiles',
        'load-select',
        'load-context-menu',
        'load-positioning',
      };
      final refused = client.refusedOptions.keys.toSet().difference(lua);
      // A Mac's has no Wayland.
      expect(
        refused.difference({
          if (Platform.isMacOS) 'wayland-edge-pixels-pointer',
        }),
        isEmpty,
      );
    });

    // A wrong name or value among them would go unnoticed, too.
    test('leaves room beside the picture, and takes it back', () async {
      Future<List<Object?>> place() => Future.wait([
        for (final name in const [
          ...['video-margin-ratio-left', 'video-margin-ratio-right'],
          ...['keepaspect', 'video-scale-x', 'sub-use-margins'],
        ])
          client.getProperty(name),
      ]);
      final whole = await place();
      expect(whole, [0.0, 0.0, true, 1.0, true]);
      await engine.osd!.setPictureInsets(
        leftFraction: 0.125,
        rightFraction: 0.25,
      );
      expect(await place(), [0.125, 0.25, true, 1.0, true]);
      await engine.osd!.setPictureInsets();
      expect(await place(), whole);
    });

    test('tells what is typed, in every script', () async {
      expect(await after(['keypress', 'a'], 2), ['down a "a"', 'up a']);
      expect(await after(['keypress', 'A'], 2), ['down A "A"', 'up A']);
      expect(await after(['keypress', 'ä'], 2), ['down ä "ä"', 'up ä']);
      expect(await after(['keypress', '😀'], 2), ['down 😀 "😀"', 'up 😀']);
      expect(
        [
          for (final letter in ['я', 'क'])
            (await after(['keypress', letter], 2)).first.split(' ').last,
        ],
        ['"я"', '"क"'],
      );
      expect(await after(['keypress', 'KP5'], 2), ['down KP5 "5"', 'up KP5']);
      expect(await after(['keypress', 'SPACE'], 2), [
        'down SPACE " "',
        'up SPACE',
      ]);
    });

    test(
      'tells of keys that type nothing, with what is held beside them',
      () async {
        for (final key in ['BS', 'KP_ENTER', 'F11', 'Alt+F4', 'Shift+TAB']) {
          expect(await after(['keypress', key], 2), ['down $key', 'up $key']);
        }
      },
    );

    test('a key that is held repeats until another one goes down', () async {
      final held = await after(['keydown', 'LEFT'], 3);
      expect(held.take(3), ['down LEFT', 'repeat LEFT', 'repeat LEFT']);
      final joined = await after(['keydown', 'ENTER'], 2);
      expect(joined.where((input) => input != 'repeat LEFT'), [
        'up LEFT',
        'down ENTER',
      ]);
      expect((await after(['keyup'], 1)).last, 'up ENTER');
    });

    test('a click brings its place along', () async {
      // To mpv this pointer never came into the window, so it goes as a finger
      // does, with its button.
      await client.command(['mouse', '1250', '20']);
      expect(await after(['keypress', 'MBTN_LEFT'], 4), [
        'move 1250,20',
        'down MBTN_LEFT',
        'up MBTN_LEFT',
        'leave',
      ]);
    });
  });

  // A name that is wrong shows in another font, and tells nobody.
  test('mpv finds every one of the fonts by its name', () async {
    final mpv = await startMpv({
      'osd-fonts-dir': '${Directory.current.path}/assets/osd_fonts',
      'osd-font': 'Instrument Sans',
    });

    /// The box around what [text] draws.
    Future<Rect> boxOf(String text) async {
      final box = await mpv.commandNamed('osd-overlay', {
        'id': 1,
        'format': 'ass-events',
        'data': text,
        'res_x': 1920,
        'res_y': 1080,
        'z': 1,
        'compute_bounds': true,
      });
      final {'x0': num x0, 'y0': num y0, 'x1': num x1, 'y1': num y1} =
          box! as Map;
      return Rect.fromLTRB(
        x0.toDouble(),
        y0.toDouble(),
        x1.toDouble(),
        y1.toDouble(),
      );
    }

    Future<double> width(String tags) async => (await boxOf(
      assEvent(100, 100, tags, 'Hamburgefonstiv 0123456789 WWW iii'),
    )).width;

    final widths = [
      for (final face in AssFace.values)
        await width(assTextFont(80, face.weight)),
    ];
    // Each weight is a little wider than the one before.
    for (var i = 1; i < widths.length; i++) {
      expect(widths[i], greaterThan(widths[i - 1] + 5), reason: '$widths');
    }
    const arrow = '\u{e037}';
    final icon = assEvent(100, 100, assIconFont(100), arrow);
    final other = assEvent(100, 100, r'\fnNo Such Font\b0\fs100', arrow);
    expect(await boxOf(icon), isNot(await boxOf(other)));
  }, skip: skipWithoutLibmpv);
}
