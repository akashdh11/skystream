// The options panel on mpv's screen for the tests of it, on a screen of its own.
import 'dart:async';
import 'dart:convert' show utf8;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;
// How a container waits for the app's frames is nothing it shows.
// ignore_for_file: invalid_use_of_internal_member
// ignore: implementation_imports, depend_on_referenced_packages
import 'package:riverpod/src/internals.dart'
    show InternalProviderContainer, Task, Vsync;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/features/player/application/device_subtitle.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_track_actions.dart';
import 'package:skystream/features/player/application/second_subtitle.dart';
import 'package:skystream/features/player/application/subtitle_search_provider.dart';
import 'package:skystream/features/player/domain/entity/subtitle_model.dart';
import 'package:skystream/features/player/domain/side_car_subtitles.dart';
import 'package:skystream/features/player/presentation/osd/osd_host.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/panel/osd_panel.dart';
import 'package:skystream/features/player/presentation/screen/panel/player_panel.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart'
    show PlayerMetrics;
import 'package:skystream/features/player/presentation/view_models/player_panel_model.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../../../app/support/test_preferences.dart';
import '../../../../../support/player_settings_store.dart';
import '../../../support/osd_panel_app.dart';
import '../../../support/osd_scene_painter.dart';

const panelScreen = Size(1440, 810);

/// The panel on a screen of its own.
class OsdPanelStage {
  OsdPanelStage(
    PanelData data, {
    this.device = DeviceClass.desktop,
    this.locale = const Locale('en'),
    this.panes = osdPanelPanes,
    this.moves = false,
  }) : data = ValueNotifier(data);

  final ValueNotifier<PanelData> data;
  final DeviceClass device;
  final Locale locale;
  final Map<PlayerPanelTab, PanelPaneMaker> panes;

  /// Whether it slides in and out.
  final bool moves;
  final FakePlayerEngine engine = FakePlayerEngine(
    capabilities: FakePlayerEngine.everything.copyWith(
      externalSubtitles: false,
    ),
  );
  late final PlaybackNotifier playback = PlaybackNotifier(engine);
  final osd = FakeEngineOsd();
  final memory = PanelMemory();

  /// What is stored as the panel opens for the first time.
  Map<String, Object> stored = const {};
  late final Preferences preferences;

  /// Where online subtitles are looked for, and what fetches one.
  List<SubtitleProvider> sources = const [];
  Future<String?> Function(OnlineSubtitle subtitle) fetch = (_) async => null;

  /// The rates of the film that [fetch] was given.
  final List<double?> fetchedAt = [];

  /// The app's own, of which no frame ever comes: its window is hidden.
  late final ProviderContainer container;

  /// What the player was told, in its order.
  final told = <String>[];

  /// The files the app draws, each of which arrives when it is told to.
  final _asked = <Uri, Completer<List<int>?>>{};
  late final files = SideCarSubtitles(
    fetch: (url, _) => (_asked[url] = Completer()).future,
  );
  late final second = SecondSubtitle(playback);
  DeviceSubtitle? picks;

  /// What the window for it was called.
  String? pickTitle;

  /// The same ones each time, as in the app: words that change have the rows made
  /// anew.
  late final _l10n = lookupAppLocalizations(locale);
  late final panel = OsdPanel(
    l10n: () => _l10n,
    back: () => 'Back',
    onFilmKey: (key, phase, _) => told.add('${key.name} ${phase.name}'),
    memory: memory,
    panes: panes,
  );
  late final OsdHost _host;

  Future<void> show(
    WidgetTester tester, {
    PlayerPanelTab? tab,
    bool byKey = false,
  }) async {
    preferences = await testPreferences(stored);
    SubtitleSearch.debugProviders = sources;
    container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(preferences),
        deviceFactsProvider.overrideWithValue(
          const DeviceFacts(
            isTv: false,
            isDesktopOs: true,
            osLowRamFlag: false,
            is32BitUserland: false,
            totalRamMb: 8192,
          ),
        ),
        ...playerSettingsInPreferences,
        subtitleSearchProvider.overrideWith(() => _Search(fetch, fetchedAt)),
      ],
    )..scheduler.flutterVsyncs.add(_NoFrames());
    osd.resize(device == DeviceClass.tv ? const Size(960, 540) : panelScreen);
    _host = OsdHost(
      osd,
      views: {OsdLayer.panel: panel, OsdLayer.panelWaits: panel.waits},
      look: (screen, scale, measure) => OsdLook(
        PlayerMetrics(device: device, window: screen / scale),
        scale: scale,
        measure: measure,
        direction: locale.languageCode == 'ar'
            ? TextDirection.rtl
            : TextDirection.ltr,
      ),
      onEvent: panel.on,
      moves: (_) => moves,
    );
    await open(tester, tab: tab, byKey: byKey);
  }

  Future<void> open(
    WidgetTester tester, {
    PlayerPanelTab? tab,
    bool byKey = false,
  }) async {
    unawaited(
      panel
          .open(
            PanelParts(
              playback: playback,
              actions: EngineTrackActions(playback, sideCars: files),
              data: data,
              onPickSource: (index) => told.add('source $index'),
              onPickQuality: (height) => told.add('quality $height'),
              onPickEpisode: (episode) =>
                  told.add('episode ${episode.episode}'),
              sideCars: files,
              secondSubtitle: second,
              pickSubtitleFile: (_, {required title}) async {
                pickTitle = title;
                return picks;
              },
            ),
            app: panelAppOf(container),
            device: device,
            tab: tab,
            byKey: byKey,
          )
          .then((_) => told.add('closed')),
    );
    await rest(tester);
  }

  Future<void> rest(WidgetTester tester) =>
      tester.pump(const Duration(milliseconds: 40));

  Iterable<(OsdPart, Offset)> get _parts => _host.scenes.values.expand(partsOf);

  Rect? placeOf(String id) => _parts
      .where((found) => found.$1.id == id)
      .map(
        (found) => switch (found.$1) {
          OsdBox(:final rect) || OsdTextField(:final rect) => rect,
          final part => throw StateError('$part has no place'),
        }.shift(found.$2),
      )
      .firstOrNull;

  /// The upper edge of the row [id], or null if it doesn't show.
  double? topOf(String id) => placeOf('panel.row.$id')?.top;

  List<String> get texts => [
    for (final (part, _) in _parts)
      if (part case final OsdText text) ...[
        for (final said in [text.text, for (final it in text.more) it.text])
          // Where the name of a file may be parted.
          said.replaceAll('\u200B', ''),
      ],
  ];

  /// Where the first of the texts that say [text] stands.
  Offset? textAt(String text) => _parts
      .where(
        (found) => switch (found.$1) {
          final OsdText part => part.text.replaceAll('\u200B', '') == text,
          _ => false,
        },
      )
      .map((found) => (found.$1 as OsdText).at + found.$2)
      .firstOrNull;

  /// Where what turns in the panel is drawn, as mpv is told.
  String? get ring =>
      RegExp(r'\\pos\([^)]*\)')
          .firstMatch(osd.layers[OsdLayer.panelWaits.index] ?? '')?[0];

  /// The line to type into.
  OsdTextField get field =>
      _parts.map((found) => found.$1).whereType<OsdTextField>().single;

  /// The rows that show, by their ids.
  List<String> get rows => [
    for (final (part, _) in _parts)
      if (part.id case final id? when id.startsWith('panel.row.'))
        id.substring('panel.row.'.length),
  ];

  /// The part with the ring round it, which is two boxes without an id behind the
  /// part's own.
  String? get focus => panel.focus;

  Future<void> moveTo(WidgetTester tester, Offset at) async {
    osd.move(at.dx, at.dy);
    await rest(tester);
  }

  Future<void> click(WidgetTester tester, String id) async {
    final place = placeOf(id);
    expect(place, isNotNull, reason: '$id is on the screen');
    await clickAt(tester, place!.center);
  }

  Future<void> clickAt(WidgetTester tester, Offset at) async {
    await moveTo(tester, at);
    osd.press('MBTN_LEFT');
    // Long enough for no second click.
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Each of [keys], as mpv calls them.
  Future<void> keys(WidgetTester tester, String keys) async {
    for (final key in keys.split(' ')) {
      osd.press(key);
      await rest(tester);
    }
  }

  /// Types [text] letter by letter, as a keyboard for its script sends it.
  Future<void> type(WidgetTester tester, String text) async {
    for (final letter in text.characters) {
      osd.press(letter == ' ' ? 'SPACE' : letter, text: letter);
      await tester.idle();
    }
    await rest(tester);
  }

  Future<void> wheel(WidgetTester tester, String way, Offset at) async {
    await moveTo(tester, at);
    osd.press(way);
    await rest(tester);
  }

  /// Whether a file is waited for that the app draws itself.
  bool get waitsForFile => _asked.isNotEmpty;

  void arrives(String url) => _asked
      .remove(Uri.parse(url))!
      .complete(utf8.encode('1\n00:00:01,000 --> 00:00:02,000\nA\n'));

  Future<void> close(WidgetTester tester) async {
    panel.dispose();
    _host.dispose();
    expect(osd.layers, isEmpty);
    second.dispose();
    files.dispose();
    data.dispose();
    playback.dispose();
    await engine.dispose();
    container.dispose();
    SubtitleSearch.debugProviders = null;
  }
}

/// The app's search, but for the fetching of a file, which needs a network and a
/// folder. [rates] are the film's that it was given.
class _Search extends SubtitleSearch {
  _Search(this.fetch, this.rates);

  final Future<String?> Function(OnlineSubtitle subtitle) fetch;
  final List<double?> rates;

  @override
  Future<String?> downloadAndPrepare(
    OnlineSubtitle subtitle, {
    int? season,
    int? episode,
    double? frameRate,
  }) {
    rates.add(frameRate);
    return fetch(subtitle);
  }
}

/// The app's window draws nothing, so nothing that waits for its next frame is
/// ever done.
class _NoFrames implements Vsync {
  @override
  void Function()? scheduleRefresh(Task task) => null;

  @override
  void Function()? scheduleDispose(Task task) => null;
}
