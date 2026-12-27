// The options panel on mpv's screen: what a mouse, the wheel, a finger and the
// keys do in it, with the app's own tabs over a player that only notes what it is
// asked. How it looks is the matter of osd_panel_looks_test.dart.

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart' show initializeDateFormatting;
import 'package:nightfall/nightfall.dart' show DeviceClass, NfLinedTabs;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:skystream/features/player/presentation/osd/osd_host.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/panel/osd_panel.dart';
import 'package:skystream/features/player/presentation/osd/panel/panel_pane.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show PlayerMetrics;
import 'package:skystream/features/player/presentation/view_models/player_panel_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart';

import '../../../support/osd_scene_painter.dart' show partsOf;
import 'osd_panel_stage.dart';

/// In the list, whatever it holds.
const _list = Offset(1200, 500);
const _film = Offset(300, 400);

void _test(
  String name,
  OsdPanelStage Function() make,
  Future<void> Function(WidgetTester tester, OsdPanelStage stage) body,
) => testWidgets(name, (tester) async {
  final stage = make();
  await body(tester, stage);
  await stage.close(tester);
  // The app draws no frame while its window is hidden.
  expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
});

/// What holds a text together in a page of the other direction.
String _held(String text) => '\u2068$text\u2069';

PanelData _links(int count, {int playing = 0, List<int> heights = const []}) =>
    PanelData(
      sources: [
        for (var i = 0; i < count; i++)
          StreamResult(
            url: 'https://a.test/$i',
            source: 'Film $i ${const ['1080p', '720p'][i % 2]}',
          ),
      ],
      currentSourceIndex: playing,
      qualityLadder: heights,
    );

List<Episode> _season(int season, int count) => [
  for (var i = 1; i <= count; i++)
    Episode(
      name: 'Part $i',
      url: 'https://a.test/$season/$i',
      season: season,
      episode: i,
    ),
];

TrackInfo _track(TrackType type, String id, String label, {bool on = false}) =>
    TrackInfo(ref: TrackRef(type, id), label: label, selected: on);

List<TrackInfo> get _tracks => [
  _track(TrackType.audio, 'a1', 'English', on: true),
  _track(TrackType.audio, 'a2', 'Hindi'),
  _track(TrackType.text, 't1', 'English', on: true),
  _track(TrackType.text, 't2', 'Hindi'),
  _track(TrackType.text, 't3', 'Tamil'),
];

OsdPanelStage _withTracks({
  DeviceClass device = DeviceClass.desktop,
  Locale locale = const Locale('en'),
}) => OsdPanelStage(_links(3), device: device, locale: locale)
  ..playback
  ..engine.setTracks(_tracks);

/// One row, which is busy for as long as [_isBusy] says, and closes the panel.
final class _BusyPane extends ContentPane<String> {
  _BusyPane(super.desk, this._isBusy, [ProviderListenable<int>? provider]) {
    follow(_isBusy);
    if (provider != null) followProvider(provider);
  }

  final ValueNotifier<bool> _isBusy;

  @override
  PanelContent<String> content() => PanelContent([
    PanelSection(
      rows: [
        PanelOption(id: 'one', does: 'one', title: 'One', busy: _isBusy.value),
      ],
    ),
  ]);

  @override
  void ask(String does) => desk.close();
}

void main() {
  setUpAll(() async {
    await initializeDateFormatting();
    await OsdTextMeasurer.load();
  });

  group('a long list', () {
    _test(
      'of 500 episodes draws those in view, with the one that plays among them',
      () {
        final all = _season(1, 500);
        return OsdPanelStage(
          PanelData(episodes: all, currentEpisode: all[249]),
        );
      },
      (tester, stage) async {
        await stage.show(tester, tab: PlayerPanelTab.episodes);
        expect(stage.rows.length, inInclusiveRange(8, 18));
        expect(stage.texts, contains('250. Part 250'));
        expect(stage.texts, isNot(contains('1. Part 1')));
      },
    );

    _test(
      "of episodes is under its seasons, which go by their provider's names",
      () {
        final all = [..._season(1, 3), ..._season(2, 3), ..._season(3, 3)];
        return OsdPanelStage(
          PanelData(
            episodes: all,
            seasonNames: const [
              SeasonName(season: 1, name: 'The Valley'),
              SeasonName(season: 2, name: 'The Ridge', displaySeason: 2),
            ],
            currentEpisode: all.first,
          ),
        );
      },
      (tester, stage) async {
        await stage.show(tester, tab: PlayerPanelTab.episodes);
        expect(
          stage.texts,
          containsAll(['The Valley', 'Season 2: The Ridge', 'Season 3']),
        );
        expect(stage.texts, contains('1. Part 1'));
      },
    );

    _test(
      'goes a step with the wheel, and no further than its ends',
      () {
        return OsdPanelStage(_links(40));
      },
      (tester, stage) async {
        await stage.show(tester);
        final top = stage.topOf('2')!;
        await stage.wheel(tester, 'WHEEL_DOWN', _list);
        expect(stage.topOf('2'), closeTo(top - 100, 1));
        await stage.wheel(tester, 'WHEEL_UP', _list);
        await stage.wheel(tester, 'WHEEL_UP', _list);
        expect(stage.topOf('2'), top);
        for (var i = 0; i < 60; i++) {
          stage.osd.press('WHEEL_DOWN');
        }
        await stage.rest(tester);
        final last = stage.placeOf('panel.row.39')!;
        // With the room under the last one, as over the first.
        expect(last.bottom, closeTo(panelScreen.height - 6, 1));
        // Beside the panel it is for nothing.
        await stage.wheel(tester, 'WHEEL_UP', _film);
        expect(stage.placeOf('panel.row.39'), last);
      },
    );

    _test(
      'goes with a finger, which presses nothing by that',
      () {
        return OsdPanelStage(_links(40));
      },
      (tester, stage) async {
        await stage.show(tester);
        final top = stage.topOf('5')!;
        final at = stage.placeOf('panel.row.5')!.center;
        await stage.moveTo(tester, at);
        stage.osd.down('MBTN_LEFT');
        for (var by = 10; by <= 60; by += 10) {
          await stage.moveTo(tester, at - Offset(0, by.toDouble()));
        }
        stage.osd.up('MBTN_LEFT');
        await tester.pump(const Duration(milliseconds: 400));
        expect(stage.topOf('5'), closeTo(top - 60, 1));
        expect(stage.told, isEmpty);
        // The next press is one again.
        await stage.click(tester, 'panel.row.5');
        expect(stage.told, ['source 5', 'closed']);
      },
    );
  });

  group('a click', () {
    _test(
      'on a link closes the panel first, then tells which',
      () {
        return OsdPanelStage(_links(9));
      },
      (tester, stage) async {
        await stage.show(tester);
        await stage.click(tester, 'panel.row.3');
        expect(stage.told, ['source 3', 'closed']);
        expect(stage.panel.isOpen, isFalse);
        expect(stage.osd.layers, isEmpty);
      },
    );

    _test(
      'beside the panel closes it; on its ground it does nothing',
      () {
        return OsdPanelStage(_links(2));
      },
      (tester, stage) async {
        await stage.show(tester);
        await stage.clickAt(tester, _list);
        expect(stage.panel.isOpen, isTrue);
        await stage.clickAt(tester, _film);
        expect(stage.told, ['closed']);
      },
    );

    _test(
      'on the × closes it, and so does the mouse\'s own Back',
      () {
        return OsdPanelStage(_links(2));
      },
      (tester, stage) async {
        await stage.show(tester);
        await stage.click(tester, 'panel.close');
        expect(stage.panel.isOpen, isFalse);
        await stage.open(tester);
        stage.osd.press('MBTN_BACK');
        await stage.rest(tester);
        expect(stage.told, ['closed', 'closed']);
      },
    );

    _test('on a tab opens it, and the next panel opens there', _withTracks, (
      tester,
      stage,
    ) async {
      await stage.show(tester);
      await stage.click(tester, 'panel.tab.audio');
      expect(stage.rows, contains('track.Hindi'));
      stage.panel.close();
      await stage.open(tester);
      expect(stage.rows, contains('track.Hindi'));
    });

    _test(
      'on a chip leaves the links of that quality',
      () {
        return OsdPanelStage(_links(8));
      },
      (tester, stage) async {
        await stage.show(tester);
        await stage.click(tester, 'panel.chip.p1080');
        expect(stage.rows, ['0', '2', '4', '6']);
        await stage.click(tester, 'panel.chip.p1080');
        expect(stage.rows, hasLength(8));
        expect(stage.told, isEmpty);
      },
    );
  });

  group('a delay', () {
    Iterable<String> delays(OsdPanelStage stage) =>
        stage.engine.calls.where((call) => call.contains('elay'));

    _test(
      'goes a step with each click, also with two quick ones',
      _withTracks,
      (tester, stage) async {
        await stage.show(tester, tab: PlayerPanelTab.audio);
        await stage.click(tester, 'panel.more.delay');
        expect(delays(stage), hasLength(1));
        stage.osd
          ..press('MBTN_LEFT')
          ..down('MBTN_LEFT')
          ..press('MBTN_LEFT_DBL')
          ..up('MBTN_LEFT');
        await tester.pump(const Duration(milliseconds: 100));
        expect(delays(stage), hasLength(3));
        expect(
          stage.playback.value.audioDelay,
          const Duration(milliseconds: 300),
        );
        await stage.click(tester, 'panel.reset.delay');
        expect(stage.playback.value.audioDelay, Duration.zero);
        expect(stage.placeOf('panel.reset.delay'), isNull);
      },
    );

    _test('goes on while the button is held, and ends with it', _withTracks, (
      tester,
      stage,
    ) async {
      await stage.show(tester, tab: PlayerPanelTab.audio);
      await stage.moveTo(tester, stage.placeOf('panel.less.delay')!.center);
      stage.osd.down('MBTN_LEFT');
      await tester.pump(const Duration(milliseconds: 390));
      expect(delays(stage), isEmpty);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final steps = delays(stage).length;
      expect(steps, inInclusiveRange(5, 7));
      stage.osd.up('MBTN_LEFT');
      await tester.pump(const Duration(seconds: 1));
      expect(delays(stage), hasLength(steps), reason: 'a hold is no click');
    });

    _test(
      'ends once the mouse has left the button, and drags nothing then',
      () {
        return _withTracks();
      },
      (tester, stage) async {
        await stage.show(tester, tab: PlayerPanelTab.audio);
        final button = stage.placeOf('panel.less.delay')!;
        await stage.moveTo(tester, button.center);
        stage.osd.down('MBTN_LEFT');
        await tester.pump(const Duration(milliseconds: 650));
        final steps = delays(stage).length;
        expect(steps, greaterThan(1));
        await stage.moveTo(tester, button.center + const Offset(0, 40));
        await tester.pump(const Duration(seconds: 1));
        expect(delays(stage), hasLength(steps));
        expect(stage.placeOf('panel.less.delay'), button);
        stage.osd.up('MBTN_LEFT');
        await tester.pump(const Duration(seconds: 1));
        expect(delays(stage), hasLength(steps));
      },
    );

    _test('steps with the arrows, where its row has the focus', _withTracks, (
      tester,
      stage,
    ) async {
      await stage.show(tester, tab: PlayerPanelTab.audio, byKey: true);
      await stage.keys(tester, 'DOWN DOWN');
      expect(stage.focus, 'panel.row.delay');
      await stage.keys(tester, 'RIGHT RIGHT LEFT');
      expect(
        stage.playback.value.audioDelay,
        const Duration(milliseconds: 100),
      );
      stage.osd
        ..down('RIGHT')
        ..repeat('RIGHT')
        ..up('RIGHT');
      await stage.rest(tester);
      expect(
        stage.playback.value.audioDelay,
        greaterThan(const Duration(milliseconds: 200)),
      );
    });

    _test(
      'is brought back by an arrow, and not changed, once the wheel has taken '
      'it away',
      () => OsdPanelStage(_links(3))
        ..playback
        ..engine.setTracks([
          for (var i = 0; i < 20; i++)
            _track(TrackType.audio, 'a$i', 'Language $i', on: i == 19),
        ]),
      (tester, stage) async {
        await stage.show(tester, tab: PlayerPanelTab.audio, byKey: true);
        await stage.keys(tester, 'DOWN');
        expect(stage.focus, 'panel.row.delay');
        for (var i = 0; i < 20; i++) {
          await stage.wheel(tester, 'WHEEL_UP', _list);
        }
        expect(stage.rows, isNot(contains('delay')));
        await stage.keys(tester, 'RIGHT');
        expect(stage.rows, contains('delay'));
        expect(stage.focus, 'panel.row.delay');
        expect(delays(stage), isEmpty);
        await stage.keys(tester, 'RIGHT');
        expect(delays(stage), hasLength(1));
      },
    );

    _test(
      'steps the other way round where the script runs from the right',
      () => _withTracks(locale: const Locale('ar')),
      (tester, stage) async {
        await stage.show(tester, tab: PlayerPanelTab.audio, byKey: true);
        await stage.keys(tester, 'DOWN DOWN LEFT');
        expect(
          stage.playback.value.audioDelay,
          const Duration(milliseconds: 100),
        );
      },
    );
  });

  _test(
    "a file's name keeps its order where the script runs from the right",
    () => OsdPanelStage(
      const PanelData(
        sources: [
          StreamResult(
            url: 'https://a.test/0',
            source: '1080p',
            fileName: '[Group] Film (2023).mkv',
            providerName: 'Orbit (new)',
          ),
        ],
        currentSourceIndex: 0,
      ),
      locale: const Locale('ar'),
    ),
    (tester, stage) async {
      await stage.show(tester);
      expect(
        stage.texts,
        containsAll([_held('[Group] Film (2023).mkv'), _held('Orbit (new)')]),
      );
    },
  );

  group('the keys', () {
    _test(
      'go from the row that holds through chips and tabs to the ×',
      () {
        return OsdPanelStage(_links(4, playing: 1));
      },
      (tester, stage) async {
        await stage.show(tester, byKey: true);
        expect(stage.focus, 'panel.row.1');
        await stage.keys(tester, 'UP');
        expect(stage.focus, 'panel.row.0');
        await stage.keys(tester, 'UP');
        // The one that is on: all of them.
        expect(stage.focus, 'panel.chip.all');
        await stage.keys(tester, 'RIGHT RIGHT');
        expect(stage.focus, 'panel.chip.p720');
        await stage.keys(tester, 'UP');
        expect(stage.focus, 'panel.tab.sources');
        await stage.keys(tester, 'RIGHT RIGHT RIGHT');
        expect(stage.focus, 'panel.close');
        await stage.keys(tester, 'LEFT');
        expect(stage.focus, 'panel.tab.subtitles');
        // It comes back to the row it left.
        await stage.keys(tester, 'DOWN');
        expect(stage.focus, 'panel.row.0');
      },
    );

    _test(
      'go round with Tab, and back with Shift',
      () {
        return OsdPanelStage(_links(2));
      },
      (tester, stage) async {
        await stage.show(tester, byKey: true);
        final stops = <String?>[];
        for (var i = 0; i < 5; i++) {
          await stage.keys(tester, 'TAB');
          stops.add(stage.focus);
        }
        expect(stops, [
          'panel.row.1',
          'panel.tab.sources',
          'panel.close',
          'panel.chip.all',
          'panel.row.0',
        ]);
        await stage.keys(tester, 'Shift+TAB');
        expect(stage.focus, 'panel.chip.all');
      },
    );

    _test('press once, however long they are held', _withTracks, (
      tester,
      stage,
    ) async {
      await stage.show(tester, tab: PlayerPanelTab.audio, byKey: true);
      await stage.keys(tester, 'DOWN');
      stage.osd
        ..down('ENTER')
        ..repeat('ENTER')
        ..repeat('ENTER')
        ..up('ENTER');
      await stage.rest(tester);
      expect(stage.engine.calls.where((call) => call.startsWith('track:')), [
        'track:audio:a2',
      ]);
      expect(stage.panel.isOpen, isTrue);
    });

    _test(
      'bring a row beyond the edge in, with a bit of the next',
      () {
        return OsdPanelStage(_links(40));
      },
      (tester, stage) async {
        await stage.show(tester, byKey: true);
        for (var i = 0; i < 20; i++) {
          await stage.keys(tester, 'DOWN');
        }
        expect(stage.focus, 'panel.row.20');
        final row = stage.placeOf('panel.row.20')!;
        expect(row.bottom, lessThan(panelScreen.height));
        expect(stage.topOf('21'), lessThan(panelScreen.height));
        expect(stage.topOf('22'), isNull);
      },
    );

    _test(
      'that play the film stay the film\'s; others do nothing',
      () {
        return OsdPanelStage(_links(2));
      },
      (tester, stage) async {
        await stage.show(tester);
        await stage.keys(tester, 'PLAYPAUSE f m');
        expect(stage.told, ['playPause down', 'playPause up']);
        expect(stage.panel.isOpen, isTrue);
        await stage.keys(tester, 'ESC');
        expect(stage.told.last, 'closed');
      },
    );

    _test(
      'are at what was pressed with the mouse last, and only then show',
      () {
        return OsdPanelStage(_links(4));
      },
      (tester, stage) async {
        await stage.show(tester);
        expect(stage.focus, isNull);
        await stage.moveTo(tester, stage.placeOf('panel.chip.p720')!.center);
        stage.osd.press('MBTN_LEFT');
        await stage.rest(tester);
        expect(stage.focus, isNull);
        await stage.keys(tester, 'LEFT');
        expect(stage.focus, 'panel.chip.p1080');
      },
    );
  });

  group('on a TV', () {
    OsdPanelStage tv() => _withTracks(device: DeviceClass.tv);

    _test('a tab opens once the focus rests on it', tv, (tester, stage) async {
      await stage.show(tester, byKey: true);
      await stage.keys(tester, 'UP UP');
      expect(stage.focus, 'panel.tab.sources');
      stage.osd
        ..press('RIGHT')
        ..press('RIGHT');
      await tester.pump(const Duration(milliseconds: 100));
      expect(stage.rows, contains('0'));
      await tester.pump(const Duration(milliseconds: 100));
      expect(stage.rows, contains('track.Tamil'));
      expect(stage.focus, 'panel.tab.subtitles');
    });

    _test(
      'one the focus was on its way to stays shut when the open one goes',
      () => OsdPanelStage(
        _links(3, heights: [1080, 720]),
        device: DeviceClass.tv,
      ),
      (tester, stage) async {
        await stage.show(tester, tab: PlayerPanelTab.quality, byKey: true);
        while (stage.focus != 'panel.tab.quality') {
          await stage.keys(tester, 'UP');
        }
        stage.osd.press('RIGHT');
        await tester.pump(const Duration(milliseconds: 50));
        final next = stage.focus;
        expect(next, isNot('panel.tab.quality'));
        stage.data.value = _links(3);
        await tester.pump(const Duration(milliseconds: 50));
        final (focus, rows) = (stage.focus, [...stage.rows]);
        expect(focus, 'panel.tab.sources');
        await tester.pump(const Duration(milliseconds: 300));
        expect(stage.focus, focus);
        expect(stage.rows, rows);
      },
    );

    _test('Down and OK open it at once and go into its list', tv, (
      tester,
      stage,
    ) async {
      await stage.show(tester, byKey: true);
      await stage.keys(tester, 'UP UP');
      stage.osd
        ..press('RIGHT')
        ..press('DOWN');
      await stage.rest(tester);
      expect(stage.focus, 'panel.row.track.English');
      await stage.keys(tester, 'UP');
      expect(stage.focus, 'panel.tab.audio');
      stage.osd
        ..press('RIGHT')
        ..press('ENTER');
      await stage.rest(tester);
      expect(stage.focus, 'panel.row.track.English');
      expect(stage.rows, contains('track.Tamil'));
    });
  });

  _test(
    'the focus on a tab that goes is on the open one then',
    () => OsdPanelStage(_links(3, heights: [1080, 720])),
    (tester, stage) async {
      await stage.show(tester, tab: PlayerPanelTab.sources, byKey: true);
      await stage.keys(tester, 'UP UP UP');
      expect(stage.focus, 'panel.tab.sources');
      while (stage.focus != 'panel.tab.quality') {
        await stage.keys(tester, 'RIGHT');
      }
      expect(stage.rows, contains('0'), reason: 'it is not chosen yet');
      stage.data.value = _links(3);
      await stage.rest(tester);
      expect(stage.placeOf('panel.tab.quality'), isNull);
      expect(stage.focus, 'panel.tab.sources');
      await stage.keys(tester, 'RIGHT LEFT');
      expect(stage.focus, 'panel.tab.sources');
    },
  );

  for (final direction in TextDirection.values) {
    testWidgets('tabs that go on past their place fade out there, clear of the '
        'open one (${direction.name})', (tester) async {
      final stage = _withTracks();
      await stage.show(tester, tab: PlayerPanelTab.sources);
      OsdLook look({double text = 1}) => OsdLook(
        PlayerMetrics(
          device: DeviceClass.desktop,
          window: const Size(820, 600),
          textScaler: TextScaler.linear(text),
        ),
        scale: 1,
        measure: OsdTextMeasurer.loaded!,
        direction: direction,
      );
      List<Rect> fades(OsdLook look) => [
        for (final (part, at) in partsOf(stage.panel.scene(look)!))
          if (part case OsdGradient(:final rect, :final from, :final to)) ...[
            // It has the panel's own colour at the edge, and none further in.
            if ((from.a, to.a) case (1, 0) || (0, 1)) rect.shift(at),
          ],
      ];
      expect(fades(look()), isEmpty);

      final large = look(text: 2);
      final isLtr = direction == TextDirection.ltr;
      final tabs = [PlayerPanelTab.sources, PlayerPanelTab.subtitles];
      for (final tab in tabs) {
        await stage.click(tester, 'panel.tab.${tab.name}');
        final drawn = partsOf(stage.panel.scene(large)!).toList();
        final open = drawn
            .where((found) => found.$1.id == 'panel.tab.${tab.name}')
            .map((found) => (found.$1 as OsdBox).rect.shift(found.$2))
            .first
            .deflate(NfLinedTabs.reachOn(DeviceClass.desktop));
        final all = fades(large);
        expect(all, isNotEmpty, reason: tab.name);
        for (final fade in all) {
          expect(fade.overlaps(open), isFalse, reason: '$tab $fade $open');
        }
        if (tab == tabs.first) {
          // More of them follows at the end alone, before the ×.
          expect(all, hasLength(1));
          expect(
            isLtr ? all.single.left : -all.single.right,
            greaterThan(isLtr ? open.right : -open.left),
          );
        }
      }
      await stage.close(tester);
    });
  }

  for (final language in ['ta', 'ml', 'kn', 'el', 'de']) {
    testWidgets(
      'an open tab with a long word leaves a piece of the ones beside '
      'it to be seen ($language)',
      (tester) async {
        final stage = _withTracks(locale: Locale(language));
        await stage.show(tester, tab: PlayerPanelTab.audio);
        await stage.click(tester, 'panel.tab.subtitles');
        final look = OsdLook(
          const PlayerMetrics(
            device: DeviceClass.phone,
            window: Size(844, 390),
            textScaler: TextScaler.linear(2),
          ),
          scale: 1,
          measure: OsdTextMeasurer.loaded!,
          direction: TextDirection.ltr,
        );
        final parts = partsOf(stage.panel.scene(look)!).toList();
        Rect tab(String name) => parts
            .where((found) => found.$1.id == 'panel.tab.$name')
            .map((found) => (found.$1 as OsdBox).rect.shift(found.$2))
            .first;
        final place = PanelMetrics(
          device: DeviceClass.phone,
          window: look.metrics.window,
        ).size.width;
        final open = tab('subtitles').deflate(NfLinedTabs.leastReach);
        expect(open.width, lessThan(place), reason: '$open');
        // The end of the word ahead of it is seen.
        final ahead = tab('audio').deflate(NfLinedTabs.leastReach);
        final fade = [
          for (final (part, at) in parts)
            if (part case OsdGradient(:final rect, :final from, :final to))
              if ((from.a, to.a) case (1, 0)) rect.shift(at),
        ].single;
        expect(
          ahead.right - fade.left,
          greaterThan(20),
          reason: '$ahead $fade',
        );
        expect(fade.right, lessThanOrEqualTo(open.left + .01));
        await stage.close(tester);
      },
    );
  }

  testWidgets('a tab that is left hears of nothing any more', (tester) async {
    final isBusy = ValueNotifier(false);
    var heard = 0;
    final provider = Provider.autoDispose((ref) {
      heard++;
      ref.onCancel(() => heard--);
      return 0;
    });
    final stage = OsdPanelStage(
      _links(3),
      panes: {
        ...osdPanelPanes,
        PlayerPanelTab.sources: (desk) => _BusyPane(desk, isBusy, provider),
      },
    );
    await stage.show(tester, tab: PlayerPanelTab.sources);
    // ignore: invalid_use_of_protected_member
    bool isHeard() => isBusy.hasListeners;
    expect((isHeard(), heard), (true, 1));
    // What it lists is made anew.
    isBusy.value = true;
    await stage.rest(tester);
    expect(stage.osd.layers, hasLength(2), reason: 'a spinner turns');
    stage.panel.close();
    await stage.rest(tester);
    expect((isHeard(), heard), (false, 0));
    await stage.close(tester);
  });

  group('a page', () {
    _test(
      'has its Back in "Full screen mode", which looks like a TV, too',
      () => _withTracks(device: DeviceClass.tv),
      (tester, stage) async {
        await stage.show(tester, tab: PlayerPanelTab.subtitles);
        await stage.click(tester, 'panel.row.second');
        expect(stage.placeOf('panel.tab.audio'), isNull);
        await stage.click(tester, 'panel.back');
        expect(stage.placeOf('panel.tab.audio'), isNotNull);
        await stage.keys(tester, 'ENTER UP UP');
        while (stage.focus!.startsWith('panel.row.')) {
          await stage.keys(tester, 'UP');
        }
        expect(stage.focus, 'panel.back');
        await stage.keys(tester, 'ENTER');
        expect(stage.focus, 'panel.row.second');
      },
    );

    _test(
      'opens over its tab and goes back to the row that opened it',
      () {
        return _withTracks();
      },
      (tester, stage) async {
        await stage.show(tester, tab: PlayerPanelTab.subtitles, byKey: true);
        while (stage.focus != 'panel.row.second') {
          await stage.keys(tester, 'DOWN');
        }
        await stage.keys(tester, 'ENTER');
        expect(stage.placeOf('panel.back'), isNotNull);
        expect(stage.placeOf('panel.tab.audio'), isNull);
        expect(stage.focus, startsWith('panel.row.'));
        await stage.keys(tester, 'ESC');
        expect(stage.focus, 'panel.row.second');
        expect(stage.panel.isOpen, isTrue);
        await stage.click(tester, 'panel.row.second');
        await stage.click(tester, 'panel.back');
        expect(stage.placeOf('panel.tab.audio'), isNotNull);
        // A click beside it closes the page and the panel in one.
        await stage.click(tester, 'panel.row.second');
        await stage.clickAt(tester, _film);
        expect(stage.told, ['closed']);
      },
    );

    _test('goes with its tab', _withTracks, (tester, stage) async {
      stage.data.value = _links(3, heights: [1080, 720]);
      await stage.show(tester, tab: PlayerPanelTab.subtitles);
      await stage.click(tester, 'panel.row.second');
      expect(stage.placeOf('panel.back'), isNotNull);
      stage.panel.close();
      await stage.open(tester, tab: PlayerPanelTab.quality);
      expect(stage.rows, contains('1080'));
      stage.data.value = _links(3);
      await stage.rest(tester);
      expect(stage.rows, isNot(contains('1080')));
      expect(stage.panel.isOpen, isTrue);
    });
  });

  group('while it is open', () {
    _test(
      'the focus on Retry comes to the one that is on, once there are some',
      () => OsdPanelStage(_links(3))
        ..playback
        ..engine.setTracks(const []),
      (tester, stage) async {
        await stage.show(tester, tab: PlayerPanelTab.audio, byKey: true);
        expect(stage.focus, 'panel.row.retry');
        stage.engine.setTracks([
          for (var i = 0; i < 30; i++)
            _track(TrackType.audio, 'a$i', 'Language $i', on: i == 20),
        ]);
        await stage.rest(tester);
        expect(stage.rows, isNot(contains('retry')));
        expect(stage.focus, 'panel.row.track.Language 20');
        expect(stage.rows, contains('track.Language 20'), reason: 'in sight');
      },
    );

    _test(
      'whoever has gone on from Retry by then stays where they are',
      () => OsdPanelStage(_links(3))
        ..playback
        ..engine.setTracks(const []),
      (tester, stage) async {
        await stage.show(tester, tab: PlayerPanelTab.audio, byKey: true);
        await stage.keys(tester, 'DOWN');
        expect(stage.focus, 'panel.row.delay');
        stage.engine.setTracks(_tracks);
        await stage.rest(tester);
        expect(stage.texts, contains('Hindi'));
        expect(stage.focus, 'panel.row.delay');
      },
    );

    _test(
      'the row with the focus stays where it is as others come',
      () {
        return OsdPanelStage(_links(20, playing: 10));
      },
      (tester, stage) async {
        await stage.show(tester, byKey: true);
        final top = stage.topOf('10');
        stage.data.value = _links(60, playing: 10);
        await stage.rest(tester);
        expect(stage.topOf('10'), closeTo(top!, 1));
        expect(stage.focus, 'panel.row.10');
        // Those from the end go: the one that is left has the focus.
        await stage.keys(tester, 'DOWN DOWN');
        stage.data.value = _links(12, playing: 10);
        await stage.rest(tester);
        expect(stage.focus, 'panel.row.11');
      },
    );

    _test('a file that is added is on, and the list opens on it', _withTracks, (
      tester,
      stage,
    ) async {
      await stage.show(tester, tab: PlayerPanelTab.subtitles, byKey: true);
      stage.picks = (uri: Uri.parse('https://a.test/mine.srt'), name: 'Mine');
      await stage.click(tester, 'panel.row.load');
      expect(stage.pickTitle, 'Load subtitle file');
      stage.arrives('https://a.test/mine.srt');
      await tester.pump(const Duration(milliseconds: 40));
      expect(stage.texts, contains('Mine'));
      await stage.keys(tester, 'DOWN UP');
      expect(stage.focus, startsWith('panel.row.file.'));
    });

    final isBusy = ValueNotifier(false);
    _test(
      'its spinner turns on a layer of its own, and only then',
      () => OsdPanelStage(
        _links(1),
        panes: {PlayerPanelTab.sources: (desk) => _BusyPane(desk, isBusy)},
      ),
      (tester, stage) async {
        final waits = OsdLayer.panelWaits.index;
        await stage.show(tester);
        expect(stage.osd.layers.keys, [OsdLayer.panel.index]);
        isBusy.value = true;
        await stage.rest(tester);
        final first = stage.osd.layers[waits];
        expect(first, isNotNull);
        final below = stage.osd.layers[OsdLayer.panel.index];
        await tester.pump(const Duration(milliseconds: 80));
        expect(stage.osd.layers[waits], isNot(first));
        expect(stage.osd.layers[OsdLayer.panel.index], below);
        // One that waits is not to be pressed again.
        await stage.click(tester, 'panel.row.one');
        expect(stage.told, isEmpty);
        isBusy.value = false;
        await stage.rest(tester);
        expect(stage.osd.layers[waits], isNull);
        await stage.click(tester, 'panel.row.one');
        expect(stage.told, ['closed']);
      },
    );

    _test(
      'a glyph under a mouse that rests has its name beside it',
      () {
        return OsdPanelStage(_links(2));
      },
      (tester, stage) async {
        await stage.show(tester);
        await stage.moveTo(tester, stage.placeOf('panel.close')!.center);
        expect(stage.texts, isNot(contains('Close')));
        await tester.pump(const Duration(milliseconds: 500));
        await stage.rest(tester);
        expect(stage.texts, contains('Close'));
        await stage.moveTo(tester, _list);
        expect(stage.texts, isNot(contains('Close')));
      },
    );
  });
}
