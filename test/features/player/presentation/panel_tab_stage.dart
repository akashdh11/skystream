import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        DeviceClass,
        InputModalityScope,
        NfButton,
        NfToastController,
        NfToastHost,
        NfToastRelay,
        TvTextEntry,
        TvTextEntryScope;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart' show FormFactorPreset, press, tabTo;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart';
import 'package:skystream/features/player/application/device_subtitle.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_track_actions.dart';
import 'package:skystream/features/player/application/second_subtitle.dart';
import 'package:skystream/features/player/domain/side_car_subtitles.dart';
import 'package:skystream/features/player/presentation/screen/panel/player_panel.dart';
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart'
    show PanelMemory;

import '../../../app/support/test_preferences.dart';
import '../../../support/app_golden.dart' show pumpAppScreen;
import '../../../support/player_settings_store.dart';

export 'package:skystream/features/player/presentation/screen/panel/player_panel.dart'
    show EpisodeProgress, EpisodeProgressLookup, PanelData, PlayerPanelTab;

/// The options panel with the app's own tabs, over nothing. What a tab does is
/// asked of a [FakePlayerEngine] or told to the player, [told].
class PanelTabStage {
  PanelTabStage(
    PanelData data, {
    EngineCapabilities capabilities = FakePlayerEngine.everything,
  }) : data = ValueNotifier(data),
       engine = FakePlayerEngine(capabilities: capabilities) {
    addTearDown(this.data.dispose);
    addTearDown(toasts.dispose);
    addTearDown(playback.dispose);
  }

  final ValueNotifier<PanelData> data;
  final FakePlayerEngine engine;
  late final PlaybackNotifier playback = PlaybackNotifier(engine);
  late PlayerTrackActions actions = EngineTrackActions(playback);
  EpisodeProgressLookup? episodeProgress;
  SideCarSubtitles? sideCars;
  SecondSubtitle? secondSubtitle;

  /// What the device's own way to choose a file answers.
  PickDeviceSubtitle pickSubtitleFile = (_, {required title}) async => null;

  /// The player's own toasts, which are drawn beside the panel.
  final toasts = NfToastController();

  /// What is stored. Empty, unless a test brings its own.
  Preferences? preferences;

  /// The app's own, for the pages that read them.
  List<Override> overrides = const [];

  /// What lies under the panel, instead of nothing.
  Widget under = const SizedBox.shrink();

  /// What stands round the whole app.
  Widget Function(Widget app)? around;

  /// How a TV asks for a text.
  TvTextEntry? entry;

  /// Whether the panel takes the focus as it opens, as it does for a remote. For
  /// a finger it doesn't.
  bool focusOnOpen = true;

  /// What the player heard, in its order.
  final List<String> told = [];

  /// Whether the panel was still what is on top as each pick was heard.
  final List<bool> openAtPick = [];

  void _picked(BuildContext context, String what) {
    told.add(what);
    openAtPick.add(!ModalRoute.of(context)!.isCurrent);
  }

  static const String _opener = 'stage.open';

  Future<void> pump(
    WidgetTester tester,
    FormFactorPreset preset, {
    required PlayerPanelTab tab,
    Locale? locale,
    double text = 1,
    bool looksLikeTv = false,
    bool settle = true,
  }) async {
    final prefs = preferences ??= await testPreferences();
    await pumpAppScreen(
      tester,
      Stack(
        fit: StackFit.expand,
        children: [
          under,
          NfToastRelay(
            toasts: toasts,
            child: Builder(
              builder: (context) => Align(
                alignment: AlignmentDirectional.bottomStart,
                child: NfButton(
                  label: 'Options',
                  stopId: _opener,
                  onPressed: () => _open(
                    context,
                    tab,
                    device: looksLikeTv ? DeviceClass.tv : null,
                  ),
                ),
              ),
            ),
          ),
          NfToastHost(
            controller: toasts,
            suppressed: const AlwaysStoppedAnimation(false),
            child: const SizedBox.expand(),
          ),
        ],
      ),
      preset: preset,
      locale: locale,
      overrides: [
        preferencesProvider.overrideWithValue(prefs),
        // Which rows there are hangs on the device.
        deviceFactsProvider.overrideWithValue(
          DeviceFacts(
            isTv: preset.device == DeviceClass.tv,
            isDesktopOs: preset.device == DeviceClass.desktop,
            osLowRamFlag: false,
            is32BitUserland: false,
            totalRamMb: 8192,
          ),
        ),
        ...playerSettingsInPreferences,
        ...overrides,
      ],
      around: (navigator) {
        // As the app has it, which holds its own back while the player is up.
        final toasted = NfToastHost(
          suppressed: const AlwaysStoppedAnimation(true),
          child: navigator,
        );
        Widget app = switch (entry) {
          final entry? => TvTextEntryScope(entry: entry, child: toasted),
          null => toasted,
        };
        if (looksLikeTv) app = InputModalityScope(television: true, child: app);
        if (around case final around?) app = around(app);
        if (text == 1) return app;
        return Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(text)),
            child: app,
          ),
        );
      },
    );
    await tabTo(tester, _opener);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    if (settle) {
      await tester.pumpAndSettle();
    } else {
      await tester.pump();
    }
  }

  Future<void> _open(
    BuildContext context,
    PlayerPanelTab tab, {
    DeviceClass? device,
  }) async {
    await showPlayerPanel(
      context,
      playback: playback,
      actions: actions,
      data: data,
      initialTab: tab,
      device: device,
      focusOnOpen: focusOnOpen,
      memory: PanelMemory(),
      onPickSource: (index) => _picked(context, 'source $index'),
      onPickQuality: (height) => _picked(context, 'quality $height'),
      onPickEpisode: (episode) =>
          _picked(context, 'episode ${episode.season}-${episode.episode}'),
      onPickFile: (file) => _picked(context, 'file ${file.index}'),
      episodeProgress: episodeProgress,
      sideCars: sideCars,
      secondSubtitle: secondSubtitle,
      pickSubtitleFile: (kinds, {required title}) =>
          pickSubtitleFile(kinds, title: title),
    );
    told.add('closed');
  }
}

/// Presses [keys], as [press] writes them, and waits until all is still.
Future<void> pressAndSettle(WidgetTester tester, String keys) async {
  await press(tester, keys);
  await tester.pumpAndSettle();
}
