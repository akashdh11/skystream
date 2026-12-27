/// The options panel over a bright picture, on each kind of device: its two
/// shapes, a page, a value that steps, and what it says without rows. What the
/// tabs hold is only to show the frame.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfIcons;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, press, skipGoldens, tabTo;
import 'package:skystream/features/player/presentation/screen/panel/panel_rows.dart';
import 'package:skystream/features/player/presentation/screen/panel/player_panel.dart';
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart';

import '../../../support/app_golden.dart' show loadAppTestFonts;
import 'player_panel_stage.dart';

/// Where the film would be: bright, so that a glass panel would show. In bands,
/// since a picture with a smooth gradient takes ten times the room.
const Widget _film = Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    Expanded(child: ColoredBox(color: Color(0xFF1B6B7A))),
    Expanded(child: ColoredBox(color: Color(0xFFE8D9A0))),
    Expanded(child: ColoredBox(color: Color(0xFF6B2D5C))),
  ],
);

/// A tab with one of everything.
const PanelContent<String> _mixed = PanelContent([
  PanelSection(
    caption: 'Tracks',
    notes: [PanelNote('This source has no Hindi track. The first one is on.')],
    rows: [
      PanelOption(
        id: 'en',
        does: 'en',
        title: 'English',
        line: 'Dolby Digital Plus · 5.1 · 640 kbps',
        chosen: true,
      ),
      PanelOption(
        id: 'ta',
        does: 'ta',
        title: 'Tamil',
        line: 'AAC · Stereo',
        chosen: false,
        busy: true,
      ),
      PanelOption(
        id: 'te',
        does: 'te',
        title: 'Telugu, with a name so long that it goes on in a second line',
        line: "It couldn't be loaded",
        failed: true,
        chosen: false,
        tags: [
          PanelTag('1080p', tone: PanelTagTone.strong),
          PanelTag('6.4 GB'),
          PanelTag('Now', tone: PanelTagTone.now),
          PanelTag("Won't play", tone: PanelTagTone.bad),
        ],
      ),
    ],
  ),
  PanelSection(
    caption: 'Timing',
    rows: [
      PanelStepper(
        id: 'delay',
        does: 'delay',
        title: 'Audio delay',
        value: '+150 ms',
        less: '+100 ms',
        more: '+200 ms',
        widest: ['−10000 ms'],
        canReset: true,
      ),
      PanelOption(
        id: 'style',
        does: 'style',
        title: 'Subtitle style',
        opens: true,
      ),
    ],
  ),
]);

Widget _tab(BuildContext context, PanelHost panel, PanelData data) =>
    PanelRows<String>(
      panel: panel,
      id: 'mixed',
      content: _mixed,
      onPress: (_) {},
      onStep: (_, _, {required held}) {},
    );

Widget _empty(BuildContext context, PanelHost panel, PanelData data) =>
    PanelRows<String>(
      panel: panel,
      id: 'empty',
      content: const PanelContent([
        PanelSection(
          blank: PanelBlank.empty('No subtitles', icon: NfIcons.info),
        ),
      ]),
      onPress: (_) {},
    );

void main() {
  setUpAll(loadAppTestFonts);

  Future<PanelStage> open(
    WidgetTester tester,
    FormFactorPreset preset, {
    PlayerPanelTab? tab,
    Locale? locale,
    double text = 1,
    Map<PlayerPanelTab, PanelTabBuilder> instead = const {},
    String keys = '',
  }) async {
    final stage = PanelStage(
      data: linksOf(links(12), playing: 1, heights: [1080, 720], height: 720),
    )..instead = instead;
    final steered = preset.isTv || preset == FormFactorPreset.desktop;
    await stage.pump(
      tester,
      preset,
      behind: _film,
      tab: tab,
      locale: locale,
      text: text,
      focusOnOpen: steered,
    );
    if (steered) {
      await tabTo(tester, PanelStage.opener);
      await press(tester, 'O');
    } else {
      await tester.tap(find.text('Options'));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await press(tester, keys);
    await tester.pump(const Duration(milliseconds: 300));
    return stage;
  }

  const devices = [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.phoneLandscape,
    FormFactorPreset.tabletLandscape,
    FormFactorPreset.desktop,
    FormFactorPreset.tv,
  ];

  for (final preset in devices) {
    testWidgets('golden: the panel, ${preset.name}', (tester) async {
      await open(tester, preset);
      await expectLater(
        find.byType(WidgetsApp),
        matchesGoldenFile('goldens/player_panel_${preset.name}.png'),
      );
    }, skip: skipGoldens);

    testWidgets('golden: one of everything, ${preset.name}', (tester) async {
      await open(
        tester,
        preset,
        tab: PlayerPanelTab.audio,
        instead: {PlayerPanelTab.audio: _tab},
      );
      await expectLater(
        find.byType(WidgetsApp),
        matchesGoldenFile('goldens/player_panel_rows_${preset.name}.png'),
      );
    }, skip: skipGoldens);

    testWidgets('golden: a page, ${preset.name}', (tester) async {
      final stage = await open(tester, preset, tab: PlayerPanelTab.subtitles);
      if (preset.isTv || preset == FormFactorPreset.desktop) {
        await press(tester, 'D O');
      } else {
        await tester.tap(find.text('Subtitle style'));
      }
      await tester.pump(const Duration(milliseconds: 300));
      expect(stage.built.last, 'style');
      await expectLater(
        find.byType(WidgetsApp),
        matchesGoldenFile('goldens/player_panel_page_${preset.name}.png'),
      );
    }, skip: skipGoldens);
  }

  testWidgets('golden: nothing in a tab', (tester) async {
    await open(
      tester,
      FormFactorPreset.phoneLandscape,
      tab: PlayerPanelTab.subtitles,
      instead: {PlayerPanelTab.subtitles: _empty},
    );
    await expectLater(
      find.byType(WidgetsApp),
      matchesGoldenFile('goldens/player_panel_empty.png'),
    );
  }, skip: skipGoldens);

  testWidgets('golden: the focus on a tab and on the stepper, tv', (
    tester,
  ) async {
    await open(
      tester,
      FormFactorPreset.tv,
      tab: PlayerPanelTab.audio,
      instead: {PlayerPanelTab.audio: _tab},
      keys: 'D D D',
    );
    await expectLater(
      find.byType(WidgetsApp),
      matchesGoldenFile('goldens/player_panel_stepper_tv.png'),
    );
    await press(tester, 'U U U U');
    await tester.pump(const Duration(milliseconds: 300));
    await expectLater(
      find.byType(WidgetsApp),
      matchesGoldenFile('goldens/player_panel_strip_tv.png'),
    );
  }, skip: skipGoldens);

  for (final (preset, locale, text) in [
    (FormFactorPreset.phonePortrait, const Locale('ar'), 1.0),
    (FormFactorPreset.tv, const Locale('ar'), 1.0),
    (FormFactorPreset.phonePortrait, const Locale('kn'), 1.3),
    (FormFactorPreset.phoneLandscape, const Locale('hi'), 1.3),
    (FormFactorPreset.tv, null, 1.3),
  ]) {
    final name =
        '${preset.name}_${locale?.languageCode ?? 'en'}_'
        '${(text * 100).round()}';
    testWidgets('golden: other words, $name', (tester) async {
      await open(
        tester,
        preset,
        locale: locale,
        text: text,
        tab: PlayerPanelTab.audio,
        instead: {PlayerPanelTab.audio: _tab},
      );
      await expectLater(
        find.byType(WidgetsApp),
        matchesGoldenFile('goldens/player_panel_$name.png'),
      );
    }, skip: skipGoldens);
  }
}
