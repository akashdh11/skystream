import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, InputModalityScope, NfButton, NfInteractive;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_track_actions.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/panel/panel_rows.dart';
import 'package:skystream/features/player/presentation/screen/panel/player_panel.dart';
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart';

import '../../../support/app_golden.dart' show pumpAppScreen;

/// Links called [names], of which the one at [playing] is on.
PanelData linksOf(
  List<String> names, {
  int playing = 0,
  List<int> heights = const [],
  int? height,
}) => PanelData(
  sources: [
    for (final name in names)
      StreamResult(url: 'https://a.test/$name', source: name),
  ],
  currentSourceIndex: playing,
  qualityLadder: heights,
  qualityPick: height,
);

/// [count] names that stay with their rows: "Link 1" and on.
List<String> links(int count, {int from = 1}) => [
  for (var i = from; i < from + count; i++) 'Link $i',
];

/// The panel over a stand-in for the player, with a button that opens it, and
/// tabs that show just enough to be told apart. What they really show is the
/// other tasks'.
class PanelStage {
  PanelStage({PanelData? data})
    : data = ValueNotifier(data ?? linksOf(links(12), playing: 4)) {
    addTearDown(this.data.dispose);
    addTearDown(tracks.dispose);
    addTearDown(playback.dispose);
  }

  final ValueNotifier<PanelData> data;
  final PanelMemory memory = PanelMemory();
  final PlaybackNotifier playback = PlaybackNotifier(FakePlayerEngine());

  /// The rows of the Subtitles tab, over the one that opens its page.
  final ValueNotifier<List<String>> tracks = ValueNotifier(['English']);

  /// Which tabs and pages have been built.
  final List<String> built = [];
  final List<String> picked = [];
  bool closed = false;

  /// What some tabs show instead.
  Map<PlayerPanelTab, PanelTabBuilder> instead = const {};

  static const String opener = 'stage.open';

  Future<void> pump(
    WidgetTester tester,
    FormFactorPreset preset, {
    bool reduceMotion = false,
    Locale? locale,
    double text = 1,
    Widget? behind,
    PlayerPanelTab? tab,
    bool focusOnOpen = true,
    bool weak = false,
    DeviceClass? device,
    bool looksLikeTv = false,
    bool givesFocusBack = true,
  }) => pumpAppScreen(
    tester,
    Stack(
      fit: StackFit.expand,
      children: [
        ?behind,
        Builder(
          builder: (context) => Align(
            alignment: AlignmentDirectional.bottomStart,
            child: NfButton(
              label: 'Options',
              stopId: opener,
              onPressed: () => open(
                context,
                tab: tab,
                focusOnOpen: focusOnOpen,
                weak: weak,
                device: looksLikeTv ? DeviceClass.tv : device,
                givesFocusBack: givesFocusBack,
              ),
            ),
          ),
        ),
      ],
    ),
    preset: preset,
    reduceMotion: reduceMotion,
    locale: locale,
    around: text == 1 && !looksLikeTv
        ? null
        : (navigator) {
            // "Full screen mode" on a computer.
            final app = looksLikeTv
                ? InputModalityScope(television: true, child: navigator)
                : navigator;
            return Builder(
              builder: (context) => MediaQuery(
                data: MediaQuery.of(context)
                    .copyWith(textScaler: TextScaler.linear(text)),
                child: app,
              ),
            );
          },
  );

  Future<void> open(
    BuildContext context, {
    PlayerPanelTab? tab,
    bool focusOnOpen = true,
    bool weak = false,
    DeviceClass? device,
    bool givesFocusBack = true,
  }) async {
    closed = false;
    await showPlayerPanel(
      context,
      playback: playback,
      actions: const _NoActions(),
      data: data,
      initialTab: tab,
      focusOnOpen: focusOnOpen,
      weak: weak,
      device: device,
      givesFocusBack: givesFocusBack,
      memory: memory,
      tabs: {
        PlayerPanelTab.sources: _sources,
        PlayerPanelTab.quality: _quality,
        PlayerPanelTab.audio: _audio,
        PlayerPanelTab.subtitles: subtitles,
        ...instead,
      },
    );
    closed = true;
  }

  Widget _sources(BuildContext context, PanelHost panel, PanelData data) {
    built.add('sources');
    return PanelRows<String>(
      panel: panel,
      id: 'sources',
      content: PanelContent([
        PanelSection(
          rows: [
            for (final (i, source) in data.sources.indexed)
              PanelOption(
                id: source.source,
                does: source.source,
                title: source.source,
                line: 'PodCloud',
                chosen: i == data.currentSourceIndex,
              ),
          ],
        ),
      ]),
      onPress: (name) {
        panel.close();
        picked.add(name);
      },
    );
  }

  Widget _quality(BuildContext context, PanelHost panel, PanelData data) {
    built.add('quality');
    return PanelRows<String>(
      panel: panel,
      id: 'quality',
      content: PanelContent([
        PanelSection(
          rows: [
            for (final height in data.qualityLadder)
              PanelOption(
                id: '$height',
                does: '$height',
                title: '${height}p',
                chosen: height == data.qualityPick,
              ),
          ],
        ),
      ]),
      onPress: picked.add,
    );
  }

  Widget _audio(BuildContext context, PanelHost panel, PanelData data) {
    built.add('audio');
    return PanelRows<String>(
      panel: panel,
      id: 'audio',
      content: PanelContent([
        PanelSection(
          caption: 'Tracks',
          rows: [
            for (final (i, name) in ['English', 'Hindi', 'Tamil'].indexed)
              PanelOption(
                id: name,
                does: name,
                title: name,
                line: 'AAC · Stereo',
                chosen: i == 1,
              ),
          ],
        ),
      ]),
      onPress: picked.add,
    );
  }

  /// Its last row opens a page.
  Widget subtitles(BuildContext context, PanelHost panel, PanelData data) {
    built.add('subtitles');
    return ValueListenableBuilder(
      valueListenable: tracks,
      builder: (context, names, _) => PanelRows<String>(
        panel: panel,
        id: 'subtitles',
        content: PanelContent([
          PanelSection(
            rows: [
              for (final name in names)
                PanelOption(id: name, does: name, title: name, chosen: false),
            ],
          ),
          const PanelSection(
            rows: [
              PanelOption(
                id: 'style',
                does: 'style',
                title: 'Subtitle style',
                opens: true,
              ),
            ],
          ),
        ]),
        onPress: (what) => what == 'style'
            ? panel.openPage(
                PanelPage(title: 'Subtitle style', builder: _style),
              )
            : picked.add(what),
      ),
    );
  }

  Widget _style(BuildContext context, PanelHost panel) {
    built.add('style');
    return PanelRows<String>(
      panel: panel,
      id: 'style',
      content: const PanelContent([
        PanelSection(
          rows: [
            PanelOption(id: 'size', does: 'size', title: 'Text size'),
            PanelOption(id: 'back', does: 'back', title: 'Go back'),
          ],
        ),
      ]),
      onPress: (what) => what == 'back' ? panel.closePage() : picked.add(what),
    );
  }
}

/// The panel, while there is one.
final Finder panel = find.byKey(PlayerKeys.panel);

/// What is pressed by a press on the text [name], where that can be reached.
Finder pressable(String name) => find
    .ancestor(of: find.text(name), matching: find.byType(NfInteractive))
    .hitTestable();

/// The row called [name] of the tab or page [of].
String rowOf(String of, String name) => 'player.panel.$of.$name';

class _NoActions implements PlayerTrackActions {
  const _NoActions();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
