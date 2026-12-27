/// What the viewer does to the tracks in the side panel, on the player's
/// screen: it reaches the engine once, and stays with the title.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/source_check_provider.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'support/neutral_player_harness.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

const _two = <StreamResult>[
  StreamResult(url: 'https://a.test/film.mp4', source: 'A 1080p'),
  StreamResult(url: 'https://b.test/film.mp4', source: 'B 720p'),
];

void main() {
  late AppLocalizations l10n;

  setUp(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  Future<void> open(WidgetTester tester, String tab) async {
    await tester.tap(playerButton(PlayerStop.options));
    await settle(tester);
    await tester.tap(panelText(tab));
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await sendBack(tester);
    await settle(tester);
  }

  late FakePlayerEngine engine;

  setUp(() {
    installEngineMocks();
    engine = FakePlayerEngine();
  });
  tearDown(removeEngineMocks);

  const languages = {
    'English': 'en',
    'Hindi': 'hi',
    'Tamil': 'ta',
    'French': 'fr',
    'Spanish': 'es',
  };

  TrackInfo track(TrackType type, String id, String name, {bool on = false}) {
    return TrackInfo(
      ref: TrackRef(type, id),
      label: name,
      language: languages[name],
      selected: on,
    );
  }

  List<TrackInfo> film({String audio = 'a1', String? text}) => [
    for (final (id, name) in [('a1', 'English'), ('a2', 'Hindi')])
      track(TrackType.audio, id, name, on: id == audio),
    for (final (id, name) in [('t1', 'French'), ('t2', 'Spanish')])
      track(TrackType.text, id, name, on: id == text),
  ];

  List<String> picks() => [
    for (final call in engine.calls)
      if (call.startsWith('track:')) call,
  ];

  Future<void> play(WidgetTester tester) async {
    await pumpPlayerOn(
      tester,
      engine,
      preloadedStreams: _two,
      overrides: [sourceCheckProvider.overrideWithValue(goneCheck)],
    );
    await firstFrame(tester, engine);
    engine.setTracks(film());
    await settle(tester);
  }

  testWidgets(
    'the panel lists its tracks, and a row asks for one of them once',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await open(tester, l10n.audio);
      expect(panelText('English'), findsOneWidget);
      await tester.tap(panelText('Hindi'));
      await settle(tester);
      expect(picks(), ['track:audio:a2']);

      await tester.tap(panelText(l10n.subtitles));
      await settle(tester);
      await tester.tap(panelText('Spanish'));
      await settle(tester);
      await tester.tap(panelText(l10n.off));
      await settle(tester);
      expect(picks(), ['track:audio:a2', 'track:text:t2', 'track:text:off']);
    },
  );

  testWidgets(
    'a track that turns up joins the open list',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await open(tester, l10n.audio);
      engine.setTracks([...film(), track(TrackType.audio, 'a3', 'Tamil')]);
      await settle(tester);
      expect(panelText('Tamil'), findsOneWidget);
      await tester.tap(panelText('Tamil'));
      await settle(tester);
      expect(picks(), ['track:audio:a3']);
    },
  );

  testWidgets(
    'a pick is put back on the source after the one it was made on',
    variant: texturePlatform,
    (tester) async {
      await play(tester);
      await open(tester, l10n.audio);
      await tester.tap(panelText('Hindi'));
      engine.setTracks(film(audio: 'a2'));
      await settle(tester);
      await close(tester);

      engine.fail(FailureKind.source);
      await settle(tester);
      expect(opens(engine), hasLength(2));
      engine.calls.clear();
      await firstFrame(tester, engine);
      engine.setTracks(film());
      await settle(tester);
      expect(picks(), ['track:audio:a2']);
    },
  );

  for (final (tab, picked, asked) in [
    (l10nAudio, 'Hindi', 'track:audio:b1'),
    (l10nSubtitles, 'Spanish', 'track:text:u1'),
  ]) {
    testWidgets(
      'one of the last list picked while the next source opens goes on '
      'there: $picked',
      variant: texturePlatform,
      (tester) async {
        await play(tester);
        await open(tester, tab(l10n));
        engine.fail(FailureKind.source);
        await settle(tester);
        expect(opens(engine), hasLength(2));
        await tester.tap(panelText(picked));
        await settle(tester);
        await close(tester);

        engine.calls.clear();
        await firstFrame(tester, engine);
        engine.setTracks([
          track(TrackType.audio, 'b1', 'Hindi'),
          track(TrackType.audio, 'b2', 'English', on: true),
          track(TrackType.text, 'u1', 'Spanish'),
          track(TrackType.text, 'u2', 'French'),
        ]);
        await settle(tester);
        expect(picks(), [asked]);
      },
    );
  }
}

String l10nAudio(AppLocalizations l10n) => l10n.audio;
String l10nSubtitles(AppLocalizations l10n) => l10n.subtitles;
