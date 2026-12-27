// The Sources, the Quality and the Audio tab of the options panel: the focus,
// what a press does and in which order, and what the engine is asked.
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfChip, NfIconButton;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, skipGoldens;
import 'package:skystream/common/sources/source_rows_view.dart'
    show SourceRowTile;
import 'package:skystream/features/player/application/player_track_actions.dart';
import 'package:skystream/features/player/domain/stream_resolver.dart'
    show ProbeOutcome;
import 'package:skystream/features/player/presentation/screen/panel/panel_row_tile.dart'
    show PanelOptionTile;

import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import 'panel_tab_stage.dart';

const _tv = FormFactorPreset.tv;
const _phone = FormFactorPreset.phoneLandscape;
const _desktop = FormFactorPreset.desktop;
const _sources = PlayerPanelTab.sources;
const _audio = PlayerPanelTab.audio;

const _qualities = ['1080p', '2160p', '720p'];

/// [count] links, a third of them of each quality.
List<StreamResult> _links(int count) => [
  for (var i = 0; i < count; i++)
    StreamResult(
      url: 'https://a.test/$i',
      source: 'Film ${i + 1} ${_qualities[i % 3]} ${i + 2}.4 GB',
      providerName: i.isEven ? 'PodCloud' : 'VidBay',
    ),
];

String _row(int id) => 'player.panel.sources.$id';
String _tier(String name) => 'player.panel.tiers.$name';
String _track(String title) => 'player.panel.audio.track.$title';

TrackInfo _sound(
  String id,
  String label, {
  bool on = false,
  String? language,
  String codec = 'aac',
  int channels = 2,
}) => TrackInfo(
  ref: TrackRef(TrackType.audio, id),
  label: label,
  language: language,
  codec: codec,
  channels: channels,
  selected: on,
);

/// The ids of the links that are drawn as the one that plays.
Iterable<int> _playing(WidgetTester tester) => tester
    .widgetList<SourceRowTile>(find.byType(SourceRowTile))
    .where((tile) => tile.row.playing)
    .map((tile) => tile.row.id);

/// The rows that are drawn with a tick.
Iterable<String> _ticked(WidgetTester tester) => tester
    .widgetList<PanelOptionTile>(find.byType(PanelOptionTile))
    .where((tile) => tile.row.isChosen)
    .map((tile) => tile.row.title);

/// The picture of the film is up.
Future<void> _show(PanelTabStage stage, WidgetTester tester) async {
  stage.playback;
  await stage.engine.open(
    RemoteSource(
      uri: Uri.parse('https://a.test/film'),
      mediaType: MediaType.progressive,
    ),
    budget: BufferBudget.test,
  );
  stage.engine.becomeReady(duration: const Duration(hours: 2));
  await tester.pumpAndSettle();
}

void main() {
  group('Sources:', () {
    testWidgets('opens on the link that plays, on its first frame', (
      tester,
    ) async {
      final stage = PanelTabStage(
        PanelData(sources: _links(60), currentSourceIndex: 40),
      );
      await stage.pump(tester, _tv, tab: _sources, settle: false);
      expect(find.textContaining('Film 41 '), findsOneWidget);
      expect(
        tester.widgetList(find.byType(SourceRowTile)).length,
        lessThan(14),
      );
      await tester.pumpAndSettle();
      expectFocus(_row(40));
    });

    testWidgets('a pick closes the panel, then tells its place in the whole '
        'list', (tester) async {
      final stage = PanelTabStage(
        PanelData(sources: _links(9), currentSourceIndex: 0),
      );
      await stage.pump(tester, _tv, tab: _sources);
      List<bool> chosen() => [
        for (final chip in tester.widgetList<NfChip>(find.byType(NfChip)))
          chip.selected,
      ];
      // From the rows one comes to the chip that is on, which is all of them.
      await pressAndSettle(tester, 'U');
      expectFocus(_tier('all'));
      expect(chosen(), [true, false, false, false]);
      await pressAndSettle(tester, 'R O');
      expectFocus(_tier('p2160'));
      expect(chosen(), [false, true, false, false]);
      await pressAndSettle(tester, 'D');
      expectFocus(_row(1));
      await pressAndSettle(tester, 'D O');
      expect(stage.told, ['source 4', 'closed']);
      expect(find.byType(SourceRowTile), findsNothing);
    });

    testWidgets('“All” brings the others back, and so does the chip pressed '
        'again', (tester) async {
      final stage = PanelTabStage(
        PanelData(sources: _links(6), currentSourceIndex: 0),
      );
      await stage.pump(tester, _desktop, tab: _sources);
      final chip = find.widgetWithText(NfChip, '720p');
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(find.byType(SourceRowTile), findsNWidgets(2));
      await tester.tap(chip);
      await tester.pumpAndSettle();
      expect(find.byType(SourceRowTile), findsNWidgets(6));
      await tester.tap(chip);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NfChip, 'All'));
      await tester.pumpAndSettle();
      expect(find.byType(SourceRowTile), findsNWidgets(6));
    });

    testWidgets('another link that takes over moves the tick, not the focus', (
      tester,
    ) async {
      final links = _links(9);
      final stage = PanelTabStage(
        PanelData(sources: links, currentSourceIndex: 1),
      );
      await stage.pump(tester, _tv, tab: _sources);
      await pressAndSettle(tester, 'D D');
      expectFocus(_row(3));
      final at = tester.getRect(find.textContaining('Film 4 '));
      stage.data.value = PanelData(
        sources: links,
        currentSourceIndex: 2,
        failedSources: const {1},
        probes: const {4: ProbeOutcome.healthy},
      );
      await tester.pumpAndSettle();
      expect(_playing(tester), [2]);
      expectFocus(_row(3));
      expect(tester.getRect(find.textContaining('Film 4 ')), at);
    });

    testWidgets('opens on the first row while nothing plays', (tester) async {
      final stage = PanelTabStage(PanelData(sources: _links(9)));
      await stage.pump(tester, _tv, tab: _sources);
      expectFocus(_row(0));
      expect(_playing(tester), isEmpty);
    });

    testWidgets('a quality whose last link goes lets go of the list, and a row '
        'has the focus', (tester) async {
      final links = _links(6);
      final stage = PanelTabStage(
        PanelData(sources: links, currentSourceIndex: 0),
      );
      await stage.pump(tester, _tv, tab: _sources);
      await pressAndSettle(tester, 'U');
      for (var i = 0; focusedStopId() != _tier('p720'); i++) {
        expect(i, lessThan(3));
        await pressAndSettle(tester, 'R');
      }
      await pressAndSettle(tester, 'O');
      expect(find.byType(SourceRowTile), findsNWidgets(2));
      expectFocus(_tier('p720'));

      // Two qualities are left, and the strip with them.
      stage.data.value = PanelData(
        sources: [links[0], links[1], links[3]],
        currentSourceIndex: 0,
      );
      await tester.pumpAndSettle();
      expect(find.byType(SourceRowTile), findsNWidgets(3));
      expect(focusedStopId(), startsWith(_tier('')));

      // One is no choice: the strip goes as well.
      stage.data.value = PanelData(
        sources: [links[0], links[3]],
        currentSourceIndex: 0,
      );
      await tester.pumpAndSettle();
      expect(find.byType(NfChip), findsNothing);
      expect(focusedStopId(), startsWith('player.panel.sources.'));
    });

    testWidgets('says why links below the setting are here until the person '
        'narrows them, and that is no stop', (tester) async {
      final stage = PanelTabStage(
        PanelData(
          sources: _links(6),
          currentSourceIndex: 0,
          qualityFilteredFallback: true,
        ),
      );
      await stage.pump(tester, _tv, tab: _sources);
      final said = find.text(
        lookupAppLocalizations(const Locale('en')).playerQualityFilterDropped,
      );
      expect(said, findsOneWidget);
      expectFocus(_row(0));
      await pressAndSettle(tester, 'U R O');
      expect(focusedStopId(), startsWith(_tier('p')));
      expect(said, findsNothing);
      await pressAndSettle(tester, 'O');
      expect(said, findsOneWidget);
    });

    testWidgets('says so while the processor decodes, of that link alone', (
      tester,
    ) async {
      final links = _links(4);
      final stage = PanelTabStage(
        PanelData(sources: links, currentSourceIndex: 1),
      );
      final note = find.textContaining('Decoded in software');
      stage.engine.statsNow = const PlaybackStats(hardwareVideo: false);
      await stage.pump(tester, _phone, tab: _sources);
      expect(note, findsNothing, reason: 'nothing is decoded yet');
      await _show(stage, tester);
      expect(note, findsOneWidget);

      stage.engine.statsNow = const PlaybackStats(hardwareVideo: true);
      stage.data.value = PanelData(sources: links, currentSourceIndex: 2);
      await tester.pumpAndSettle();
      expect(note, findsNothing);
    });

    testWidgets('an engine that counts nothing is not asked', (tester) async {
      final stage = PanelTabStage(
        PanelData(sources: _links(4), currentSourceIndex: 1),
        capabilities: const EngineCapabilities(name: 'plain'),
      );
      await stage.pump(tester, _phone, tab: _sources);
      await _show(stage, tester);
      expect(tester.takeException(), isNull);
    });
  });

  group('Quality:', () {
    testWidgets('a pick closes the panel, then asks for its height', (
      tester,
    ) async {
      final stage = PanelTabStage(
        PanelData(
          sources: _links(1),
          currentSourceIndex: 0,
          qualityLadder: const [1080, 720, 480],
          qualityPick: 720,
        ),
      );
      await stage.pump(tester, _tv, tab: PlayerPanelTab.quality);
      expectFocus('player.panel.quality.720');
      await pressAndSettle(tester, 'U U O');
      expect(stage.told, ['quality null', 'closed']);
    });
  });

  testWidgets('Quality: Auto says the height that shows, also as it changes', (
    tester,
  ) async {
    final stage = PanelTabStage(
      PanelData(
        sources: _links(1),
        currentSourceIndex: 0,
        qualityLadder: const [1080, 720, 480],
      ),
    );
    await stage.pump(tester, _phone, tab: PlayerPanelTab.quality);
    expect(find.text('Auto'), findsOneWidget);
    await _show(stage, tester);
    for (final height in [1080, 480]) {
      stage.engine.emit(
        stage.engine.current.copyWith(
          videoWidth: height * 16 ~/ 9,
          videoHeight: height,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Auto · ${height}p'), findsOneWidget);
    }
    expect(_ticked(tester), ['Auto · 480p']);
    await tester.tap(find.text('480p'));
    await tester.pumpAndSettle();
    expect(stage.told, ['quality 480', 'closed']);
  });

  group('Audio:', () {
    PanelTabStage stageOf(
      List<TrackInfo> tracks, {
      EngineCapabilities capabilities = FakePlayerEngine.everything,
    }) {
      final stage = PanelTabStage(PanelData.empty, capabilities: capabilities);
      stage.playback;
      stage.engine.setTracks(tracks);
      return stage;
    }

    List<TrackInfo> three({String on = '2', String made = ''}) => [
      _sound('${made}1', 'English', on: on == '1', language: 'en'),
      _sound('${made}2', 'Track 2', on: on == '2', language: 'hi'),
      _sound('${made}3', 'Tamil', on: on == '3'),
    ];

    testWidgets('a pick asks the engine, and the tick waits for its answer', (
      tester,
    ) async {
      final picked = <TrackInfo>[];
      final stage = stageOf(three());
      stage.actions = EngineTrackActions(
        stage.playback,
        onAudioPicked: picked.add,
      );
      await stage.pump(tester, _tv, tab: _audio);
      expectFocus(_track('Hindi'));
      await pressAndSettle(tester, 'D O');
      expect(stage.engine.calls, contains('track:audio:3'));
      expect(picked.single.language, 'ta', reason: 'found again by it');
      expect(_ticked(tester), ['Hindi']);
      expect(stage.told, isEmpty, reason: 'it stays open');
      stage.engine.setTracks(three(on: '3'));
      await tester.pumpAndSettle();
      expect(_ticked(tester), ['Tamil']);
      expectFocus(_track('Tamil'));
    });

    testWidgets('one that the engine refuses reads the list again', (
      tester,
    ) async {
      final stage = stageOf(three());
      stage.actions = _Refusing(stage.playback);
      await stage.pump(tester, _phone, tab: _audio);
      await tester.tap(find.text('Tamil'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Tamil'), findsOneWidget);
    });

    testWidgets('tracks that are made again keep the focus', (tester) async {
      final stage = stageOf(three());
      await stage.pump(tester, _tv, tab: _audio);
      await pressAndSettle(tester, 'U');
      expectFocus(_track('English'));
      stage.engine.setTracks(three(made: 'again.'));
      await tester.pumpAndSettle();
      expectFocus(_track('English'));
    });

    testWidgets('with none there is Retry, and those that come take its '
        'place', (tester) async {
      final stage = stageOf(const []);
      await stage.pump(tester, _tv, tab: _audio);
      expect(find.text('No audio tracks reported'), findsOneWidget);
      expectFocus('player.panel.audio.retry');
      await pressAndSettle(tester, 'O');
      expectFocus('player.panel.audio.retry');
      stage.engine.setTracks(three());
      await tester.pumpAndSettle();
      expect(find.text('Retry'), findsNothing);
      expectFocus(_track('Hindi'));
    });

    testWidgets('and whoever has gone on from Retry by then stays where they '
        'are', (tester) async {
      final stage = stageOf(const []);
      await stage.pump(tester, _tv, tab: _audio);
      await pressAndSettle(tester, 'O D');
      expectFocus('player.panel.audio.delay');
      stage.engine.setTracks(three());
      await tester.pumpAndSettle();
      expect(find.text('Hindi'), findsOneWidget);
      expectFocus('player.panel.audio.delay');
    });

    testWidgets('a remote moves the delay in its row, and takes it back on '
        'its page', (tester) async {
      final stage = stageOf(three());
      await stage.pump(tester, _tv, tab: _audio);
      await pressAndSettle(tester, 'D D');
      expectFocus('player.panel.audio.delay');
      await pressAndSettle(tester, 'R R L');
      expect(stage.engine.calls.where((call) => call.startsWith('delays')), [
        'delays:100:0',
        'delays:200:0',
        'delays:100:0',
      ]);
      expect(find.text('+100 ms'), findsOneWidget);
      await pressAndSettle(tester, 'O');
      expectFocus('player.panel.audioDelay.delay');
      await pressAndSettle(tester, 'D O');
      expect(stage.engine.calls.last, 'delays:0:0');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expectFocus('player.panel.audio.delay');
      expect(stage.told, isEmpty);
    });

    testWidgets('a key that stays down goes by half a second', (tester) async {
      final stage = stageOf(three());
      await stage.pump(tester, _tv, tab: _audio);
      await pressAndSettle(tester, 'D D');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyRepeatEvent(LogicalKeyboardKey.arrowRight);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(stage.playback.value.audioDelay.inMilliseconds, 600);
    });

    testWidgets('a finger has buttons for it in the row', (tester) async {
      final stage = stageOf(three());
      await stage.pump(tester, _phone, tab: _audio);
      await tester.ensureVisible(find.text('0 ms'));
      await tester.pumpAndSettle();
      final buttons = find.byType(NfIconButton);
      expect(buttons, findsWidgets);
      expect(find.text('Remembered for this title'), findsOneWidget);
    });

    testWidgets('there is no delay where the engine has none', (tester) async {
      final stage = stageOf(
        three(),
        capabilities: const EngineCapabilities(name: 'plain'),
      );
      await stage.pump(tester, _phone, tab: _audio);
      expect(find.text('Audio delay'), findsNothing);
      stage.engine.changeCapabilities(FakePlayerEngine.everything);
      await tester.pumpAndSettle();
      expect(find.text('Audio delay'), findsOneWidget);
    });

    testWidgets('on a route that goes less far the row shows what is heard, '
        'and the delay stays as it was set', (tester) async {
      final stage = stageOf(three());
      const set = Duration(seconds: 5);
      await stage.playback.setDelays(audio: set);
      await stage.pump(tester, _phone, tab: _audio);
      expect(find.text('+5.0 s'), findsOneWidget);
      stage.engine.changeCapabilities(
        FakePlayerEngine.everything.copyWith(
          audioDelayMost: const Duration(seconds: 2),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('+2.0 s'), findsOneWidget);
      expect(stage.playback.value.audioDelay, set);
      stage.engine.changeCapabilities(FakePlayerEngine.everything);
      await tester.pumpAndSettle();
      expect(find.text('+5.0 s'), findsOneWidget);
    });
  });

  group('Pictures of', () {
    setUpAll(loadAppTestFonts);

    final links = [
      for (final (source, provider) in [
        ('Glass Harbor S01E07 1080p WEB-DL 2.1 GB', 'PodCloud'),
        ('Glass.Harbor.S01E07.2160p.WEB-DL.DDP5.1.HDR.H.265 6.4 GB', 'VidBay'),
        ('Glass Harbor 720p 👤 85 900 MB', 'Lumentrio'),
        ('Glass Harbor 1080p', 'StreamMoss'),
        ('Glass Harbor 480p 300 MB', 'PondStream'),
        ('Glass Harbor 1080p BluRay 8.2 GB', 'PodCloud'),
      ])
        StreamResult(
          url: 'https://a.test/${source.hashCode}',
          source: source,
          providerName: provider,
        ),
    ];

    for (final (name, preset, locale, text) in [
      ('tv', _tv, null, 1.0),
      ('phone', _phone, null, 1.0),
      ('phone_upright', FormFactorPreset.phonePortrait, null, 1.0),
      ('desktop', _desktop, null, 1.0),
      ('phone_large', _phone, null, 1.3),
      ('phone_ar', _phone, const Locale('ar'), 1.0),
      ('tv_kn', _tv, const Locale('kn'), 1.0),
    ]) {
      testWidgets('golden: sources and audio, $name', skip: skipGoldens, (
        tester,
      ) async {
        final stage = PanelTabStage(
          PanelData(
            sources: links,
            currentSourceIndex: 1,
            probes: const {
              0: ProbeOutcome.healthy,
              2: ProbeOutcome.trying,
              3: ProbeOutcome.unhealthy,
            },
            failedSources: const {3},
            playedSources: const {1},
            qualityFilteredFallback: true,
            qualityLadder: const [2160, 1080, 720],
          ),
        );
        stage.engine.statsNow = const PlaybackStats(hardwareVideo: false);
        await _show(stage, tester);
        // Of the film that is open: an opening empties the list.
        stage.engine.setTracks([
          _sound('1', 'English', on: true, codec: 'eac3', channels: 6),
          _sound('2', 'Hindi', codec: 'aac'),
          _sound('3', '', language: 'ta', codec: 'ac3', channels: 6),
          _sound('4', 'English (Commentary)'),
        ]);
        for (final tab in [_sources, _audio]) {
          await stage.pump(
            tester,
            preset,
            tab: tab,
            locale: locale,
            text: text,
            // A link that is being checked turns for as long as it is.
            settle: false,
          );
          await tester.pump(const Duration(milliseconds: 500));
          await tester.pump(const Duration(milliseconds: 500));
          await expectLater(
            find.byType(WidgetsApp),
            matchesGoldenFile('goldens/player_panel_${tab.name}_$name.png'),
          );
          await tester.sendKeyEvent(LogicalKeyboardKey.escape);
          await tester.pumpAndSettle();
        }
      });
    }
  });
}

/// An engine that has lost the track by the time it is asked.
class _Refusing extends EngineTrackActions {
  _Refusing(super.playback);

  @override
  Future<void> selectAudio(TrackInfo track) =>
      Future.error(StateError('no such track'));
}
