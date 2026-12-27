import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/device.dart';
import 'support/harness.dart';
import 'support/origin.dart';
import 'support/subtitle_files.dart';

/// Pictures of the screen, for somebody to look at: a test can't tell whether a
/// text is whole, sharp and in its place. `tool/accept.sh` puts them into
/// `build/accept/SERIAL/shots/`. A test here fails only where nothing shows.
void main() {
  useDevice();

  testWidgets('text of a file', (tester) async {
    final player = await _near(tester, 'text', 'prog.mp4', atMs: 5000);
    await player.engine.pause();
    await player.until('paused', (it) => it.paused);
    final words = await srtOnDevice('words', [
      (
        0,
        60000,
        'Grüße aus Köln – ÄÖÜß, Žižek, Ünal\n<i>Eine Stimme von draußen</i>',
      ),
      (0, 60000, r'{\an8}Ein Schild oben'),
    ]);
    await player.engine.addSubtitle(words);
    await _shoot('file_plain');
    await player.engine.setSubtitleInsets(bottomFraction: 0.3);
    await _shoot('file_controls');
    await player.engine.setSubtitleStyle(
      const SubtitleStyle(
        fontScale: 1.5,
        bold: true,
        textArgb: 0xFFFFE000,
        edge: SubtitleEdge.none,
        backgroundArgb: 0xC0000000,
        backgroundRadius: 8,
        bottomOffsetFraction: 0.02,
      ),
    );
    await player.engine.setSubtitleInsets(bottomFraction: 0);
    await _shoot('file_box');
    // Over the picture, which the box lets through.
    await player.engine.setSubtitleInsets(bottomFraction: 0.35);
    await _shoot('file_box_on_picture');
    await player.engine.setSubtitleInsets(bottomFraction: 0);
    await player.engine.setSubtitleStyle(
      const SubtitleStyle(
        fontFamily: 'serif',
        edge: SubtitleEdge.dropShadow,
        backgroundArgb: 0,
        alignment: SubtitleAlignment.left,
      ),
    );
    await _shoot('file_serif_left');
    await player.engine.setSubtitleStyle(const SubtitleStyle());
    await player.engine.addSubtitle(
      ExternalSubtitle(uri: mediaUri('text', 'accept/subs_cp1251.srt')),
    );
    await _shoot('file_cyrillic');
    await player.engine.addSubtitle(
      await srtOnDevice('scripts', [
        (0, 60000, 'שלום, עולם!\nمرحبا بالعالم'),
        (0, 60000, r'{\an8}你好，世界。こんにちは 안녕하세요 नमस्ते'),
      ]),
    );
    await _shoot('file_scripts');
  });

  testWidgets("text of the film's own", (tester) async {
    final player = await _near(tester, 'own', 'prog.mkv', atMs: 5000);
    await _pickText(player);
    await _shoot('own_srt');
    for (final (name, atMs) in [
      ('own_ass_pos', 4000),
      ('own_ass_italic', 12000),
    ]) {
      final player = await _near(tester, name, 'accept/ass.mkv', atMs: atMs);
      await _pickText(player);
      await _shoot(name);
    }
  });

  testWidgets('pictures', (tester) async {
    for (final (name, path, atMs) in [
      ('pgs', 'accept/pgs.mkv', 3000),
      ('vobsub', 'accept/samples/vobsub.mkv', 18500),
      ('dvb', 'accept/dvb.ts', 3000),
    ]) {
      final player = await _near(tester, name, path, atMs: atMs);
      await _pickText(player);
      await _shoot(name);
      await player.engine.setSubtitleInsets(bottomFraction: 0.3);
      await _shoot('${name}_controls');
    }
  });
}

/// [path], playing shortly before [atMs].
Future<Harness> _near(
  WidgetTester tester,
  String tag,
  String path, {
  required int atMs,
}) async {
  final player = await Harness.start(tester);
  await player.open(
    RemoteSource(uri: mediaUri(tag, path), mediaType: MediaType.progressive),
    start: Duration(milliseconds: atMs - 1000),
  );
  await player.until(
    '$atMs ms in',
    (it) =>
        it.clock.now >= Duration(milliseconds: atMs - 700) && it.clock.playing,
  );
  return player;
}

/// Picks the first subtitle in the film, and stops where it shows.
Future<void> _pickText(Harness player) async {
  final tracks = player.said.whereType<TracksChanged>().last.tracks;
  await player.engine.selectTrack(
    tracks.firstWhere((it) => it.ref.type == TrackType.text).ref,
  );
  await _untilShown();
  await player.engine.pause();
  await player.until('paused', (it) => it.paused);
}

Future<void> _untilShown() => waitUntil(
  () async => (await subtitles()).isNotEmpty,
  orSay: () => 'no subtitle shows',
);

Future<void> _shoot(String name) async {
  await _untilShown();
  // What was set has to be drawn.
  await Future<void>.delayed(const Duration(milliseconds: 500));
  await takeShot(name);
  expect(await subtitles(), isNotEmpty, reason: name);
}
