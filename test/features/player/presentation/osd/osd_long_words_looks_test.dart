// A long title reads on mpv's screen as it does in the app's own window, in
// English and in Arabic: the same letters from left to right, and cut at the same
// end.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        InputModalityScope,
        NfMenuAction,
        NfTheme,
        NfToast,
        NfToastController,
        showNfMenu;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    hide MediaType;
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/chrome_visibility_controller.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/domain/playback_value.dart';
import 'package:skystream/features/player/domain/source_row_status.dart';
import 'package:skystream/features/player/presentation/film_prompts.dart';
import 'package:skystream/features/player/presentation/input/player_focus.dart';
import 'package:skystream/features/player/presentation/input/player_readout.dart';
import 'package:skystream/features/player/presentation/osd/bars_scene.dart';
import 'package:skystream/features/player/presentation/osd/feedback_scene.dart';
import 'package:skystream/features/player/presentation/osd/osd_between.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/osd_menu.dart';
import 'package:skystream/features/player/presentation/osd/osd_parts.dart';
import 'package:skystream/features/player/presentation/osd/prompts_scene.dart';
import 'package:skystream/features/player/presentation/osd/tip_scene.dart';
import 'package:skystream/features/player/presentation/osd/toast_scene.dart';
import 'package:skystream/features/player/presentation/osd/torrent_scene.dart';
import 'package:skystream/features/player/presentation/screen/between_line.dart';
import 'package:skystream/features/player/presentation/screen/player_bar_button.dart'
    show barGlyph;
import 'package:skystream/features/player/presentation/screen/player_bars.dart';
import 'package:skystream/features/player/presentation/screen/player_feedback.dart';
import 'package:skystream/features/player/presentation/screen/player_look.dart';
import 'package:skystream/features/player/presentation/screen/player_prompts_view.dart';
import 'package:skystream/features/player/presentation/screen/player_toasts.dart';
import 'package:skystream/features/player/presentation/screen/torrent_card.dart';
import 'package:skystream/features/player/presentation/seek_bar_controller.dart';
import 'package:skystream/features/player/presentation/view_models/player_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_prompts.dart';
import 'package:skystream/features/player/presentation/view_models/player_seek_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/player/presentation/view_models/said_look.dart';
import 'package:skystream/features/player/presentation/view_models/startup_model.dart';
import 'package:skystream/features/player/presentation/view_models/torrent_stats.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../../support/app_golden.dart' show loadAppTestFonts;
import 'osd_long_words.dart';
import 'panel/osd_panel_picture.dart' show roomOf;

/// The app's window with [build] in it, and how mpv's is drawn there.
typedef _Stage = Future<(OsdLook, AppLocalizations)> Function(
  Widget Function(PlayerMetrics metrics) build,
);

/// Something that both draw: the widgets, and the scenes made of the same.
typedef _Thing = Future<(Finder, List<OsdScene>)> Function(
  WidgetTester tester,
  _Stage show,
  DeviceClass device,
  String title,
);

const _touch = OsdTouch();

_Thing _asks(
  PlayerPrompt Function(AppLocalizations l10n, String title) of,
) => (tester, show, device, title) async {
  final focus = PlayerFocus();
  final prompts = FilmPrompts(
    playback: ValueNotifier(const PlaybackValue(phase: PlaybackPhase.playing)),
    focus: focus,
    device: () => device,
    onAnswer: (_) {},
    onChip: () {},
  );
  final mode = ValueNotifier(ChromeMode.hidden);
  Widget asked(PlayerMetrics _) =>
      PlayerPrompts(device: device, prompts: prompts, mode: mode, focus: focus);
  addTearDown(() {
    prompts.dispose();
    focus.dispose();
    mode.dispose();
  });
  final (_, l10n) = await show(asked);
  final prompt = of(l10n, title);
  prompts.ask(prompt, null);
  final (look, _) = await show(asked);
  return (
    find.byType(PlayerPrompts),
    [
      switch (prompt) {
        ChipPrompt() => SkipLayout(look, prompt, bars: false).scene(_touch),
        UpNextPrompt() => UpNextLayout(
          look,
          prompt,
          l10n,
          bars: false,
          left: prompts.countdown?.value,
        ).scene(_touch),
        EndedPrompt() => endedScene(look, prompt, touch: _touch, l10n: l10n),
      },
    ],
  );
};

_Thing _says(PlayerSaid Function(String title) of) =>
    (tester, show, device, title) async {
      final said = of(title);
      final readout = PlayerReadout()..say(said, going: true);
      final bar = SeekBarModel(
        value: const PlaybackValue(duration: Duration(hours: 1)),
        facts: SeekFacts(device: device),
      );
      final mode = ValueNotifier(ChromeMode.hidden);
      final seekBar = ValueNotifier(bar);
      addTearDown(() {
        readout.dispose();
        mode.dispose();
        seekBar.dispose();
      });
      final (look, l10n) = await show(
        (_) => PlayerFeedback(
          device: device,
          readout: readout,
          mode: mode,
          seekBar: seekBar,
          maxVolume: 200,
        ),
      );
      return (
        find.byType(PlayerFeedback),
        [
          feedbackScene(
            look,
            SaidLook.of(
              said,
              l10n: l10n,
              seekBar: bar,
              maxVolume: 200,
              bars: false,
            ),
            titleUp: false,
          ),
        ],
      );
    };

_Thing _toast(String Function(AppLocalizations l10n, String title) of) =>
    (tester, show, device, title) async {
      final toasts = NfToastController();
      final mode = ValueNotifier(ChromeMode.hidden);
      addTearDown(toasts.dispose);
      addTearDown(mode.dispose);
      Widget toasted(PlayerMetrics _) => PlayerToasts(
        device: device,
        toasts: toasts,
        starting: false,
        mode: mode,
        unlockUp: const AlwaysStoppedAnimation(false),
        panelUp: const AlwaysStoppedAnimation(false),
        cornerAt: const AlwaysStoppedAnimation(null),
      );
      final (_, l10n) = await show(toasted);
      final toast = NfToast(of(l10n, title));
      toasts.show(toast);
      final (look, _) = await show(toasted);
      await tester.pump(const Duration(milliseconds: 500));
      return (
        find.byType(PlayerToasts),
        [toastScene(look, toast, mode: ChromeMode.hidden, panelUp: false)],
      );
    };

final _things = <String, _Thing>{
  'the title': (tester, show, device, title) async {
    final engine = FakePlayerEngine();
    final playback = PlaybackNotifier(engine);
    final chrome = ChromeVisibilityController(isPlaying: () => false);
    final seekBar = SeekBarController(
      playback,
      facts: SeekFacts(device: device),
      bufferedFraction: ValueNotifier(0.6),
    );
    final focus = PlayerFocus();
    addTearDown(() async {
      focus.dispose();
      seekBar.dispose();
      chrome.dispose();
      playback.dispose();
      await engine.dispose();
    });
    final heading = (title: title, rest: title);
    final (look, _) = await show(
      (_) => PlayerBars(
        chrome: chrome,
        mode: ValueNotifier(ChromeMode.full),
        focus: focus,
        facts: BarFacts(
          device: device,
          engine: const EngineCapabilities(name: 'fake'),
          canFullscreen: true,
        ),
        heading: heading,
        seekBar: seekBar,
        onPressed: (_) {},
        onStep: (_) {},
      ),
    );
    return (find.byType(PlayerBars), [titleScene(look, heading)]);
  },
  'the next episode': _asks(
    (l10n, title) => UpNextPrompt(
      title: title,
      number: l10n.playerSeasonEpisode(1, 4),
      length: l10n.playerRuntimeMinutes(48),
      about: '$title. $title.',
    ),
  ),
  'the end': _asks(
    (l10n, title) => EndedPrompt(said: l10n.playerFinished(title)),
  ),
  'the end of an episode': _asks(
    (l10n, title) => EndedPrompt(
      above: title,
      said: l10n.playerFinished(title),
      next: l10n.playEpisode(l10n.next, 1, 5),
    ),
  ),
  'the chip': _asks(
    (l10n, title) => SkipPrompt(
      said: l10n.playerNextEpisode,
      to: const Duration(seconds: 90),
    ),
  ),
  'a track is on': _says((title) => SaidTrack(title, audio: true)),
  'the picture fits': _says((_) => const SaidFit(VideoFit.crop)),
  "the subtitles' delay": _says(
    (_) => const SaidSubtitleDelay(Duration(milliseconds: -50)),
  ),
  'a message': _toast((_, title) => title),
  'a message with a name in it': _toast(
    (l10n, title) => l10n.playerFinished(title),
  ),
  'the torrent': (tester, show, device, title) async {
    final stats = TorrentStats(
      name: title,
      speed: '6.4 MB/s',
      peers: '142 / 180',
      amount: '412.0 MB / 1.2 GB',
      share: 0.34,
    );
    final mode = ValueNotifier(ChromeMode.hidden);
    addTearDown(mode.dispose);
    final (look, l10n) = await show(
      (_) => TorrentCard(device: device, stats: stats, mode: mode),
    );
    final scene = torrentScene(
      look,
      stats,
      l10n,
      discsUp: false,
      noticeUp: false,
    );
    return (find.byType(TorrentCard), [?scene]);
  },
  'the line between two videos': (tester, show, device, title) async {
    late StartupModel model;
    final (look, _) = await show(
      (metrics) => PlayerLook(
        device: device,
        child: Builder(
          builder: (context) {
            model = StartupModel.of(
              StartupFacts(
                sourceName: title,
                rows: const [
                  StartupRow(
                    label: 'Nimbus',
                    reachability: SourceReachability.notChecked,
                  ),
                ],
                overPicture: true,
              ),
              AppLocalizations.of(context)!,
              device: device,
            );
            return BetweenLine(metrics: metrics, model: model);
          },
        ),
      ),
    );
    return (
      find.byType(BetweenLine),
      [BetweenLayout(look, model.line).scene()],
    );
  },
  'the menu behind "More"': (tester, show, device, title) async {
    final page = GlobalKey();
    final (look, l10n) = await show((_) => SizedBox(key: page));
    final size = look.metrics.window;
    final anchor = Rect.fromLTWH(size.width - 80, size.height - 70, 48, 48);
    final rows = [
      BarButton(
        id: PlayerStop.options,
        icon: BarIcon.options,
        label: l10n.playerNameAndState(l10n.options, title),
      ),
      BarButton(
        id: PlayerStop.speed,
        icon: BarIcon.speed,
        label: title,
        on: true,
      ),
    ];
    unawaited(
      showNfMenu<PlayerStop>(
        page.currentContext!,
        anchor: anchor,
        actions: [
          for (final row in rows)
            NfMenuAction(
              label: row.label,
              value: row.id,
              icon: barGlyph(row.icon),
              current: row.on,
            ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    final menu = OsdMenu(onFilmKey: (_, _, _) {});
    addTearDown(menu.dispose);
    unawaited(menu.open(rows, anchor: (_) => anchor));
    return (
      find.byWidgetPredicate(
        (widget) => '${widget.runtimeType}'.startsWith('NfMenuList<'),
      ),
      [menu.scene(look)!],
    );
  },
  'the name of a button': (tester, show, device, title) async {
    final key = GlobalKey<TooltipState>();
    final (look, l10n) = await show(
      (_) => Align(
        alignment: Alignment.bottomCenter,
        child: Tooltip(
          key: key,
          message: title,
          child: const SizedBox.square(dimension: 48),
        ),
      ),
    );
    final button = tester.getRect(find.byType(Tooltip));
    key.currentState!.ensureTooltipVisible();
    await tester.pump(const Duration(seconds: 1));
    addTearDown(Tooltip.dismissAllToolTips);
    return (find.byType(Overlay), [tipScene(look, title, button)]);
  },
};

void main() {
  setUpAll(() async {
    await loadAppTestFonts();
    await loadArabicForPictures();
    await OsdTextMeasurer.load();
  });

  for (final MapEntry(key: name, value: thing) in _things.entries) {
    for (final language in const ['en', 'ar']) {
      for (final (window, device, text) in const [
        // As large as in the tests beside this one: with a usual title nothing may
        // be wrong there, or it is the check that is.
        (Size(1440, 810), DeviceClass.desktop, 1.0),
        (small, DeviceClass.desktop, 1.0),
        (wide, DeviceClass.desktop, 1.0),
        (Size(960, 540), DeviceClass.tv, 1.0),
        (small, DeviceClass.desktop, 2.0),
      ]) {
        final where =
            '$language, ${window.width.toInt()}, ${device.name}, $text';
        testWidgets('$name ($where)', (tester) async {
          tester.view
            ..physicalSize = window
            ..devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          final faults = <String>[];
          for (final words in Words.values) {
            Future<(OsdLook, AppLocalizations)> show(
              Widget Function(PlayerMetrics metrics) build,
            ) async {
              final metrics = PlayerMetrics(
                device: device,
                window: window,
                textScaler: TextScaler.linear(text),
              );
              late BuildContext context;
              await tester.pumpWidget(
                MaterialApp(
                  key: ValueKey(words),
                  debugShowCheckedModeBanner: false,
                  theme: NfTheme.build(device: device),
                  locale: Locale(language),
                  localizationsDelegates:
                      AppLocalizations.localizationsDelegates,
                  supportedLocales: AppLocalizations.supportedLocales,
                  builder: (context, child) =>
                      MediaQuery.withClampedTextScaling(
                        minScaleFactor: text,
                        maxScaleFactor: text,
                        child: InputModalityScope(
                          television: device == DeviceClass.tv,
                          child: FocusEngine(child: child!),
                        ),
                      ),
                  home: Builder(
                    builder: (inside) {
                      context = inside;
                      return Stack(
                        fit: StackFit.expand,
                        children: [build(metrics)],
                      );
                    },
                  ),
                ),
              );
              await tester.pump();
              await tester.pump();
              return (
                OsdLook(
                  metrics,
                  scale: 1,
                  measure: OsdTextMeasurer.loaded!,
                  direction: Directionality.of(context),
                ),
                AppLocalizations.of(context)!,
              );
            }

            final (widgets, scenes) = await thing(
              tester,
              show,
              device,
              words.title,
            );
            final look = OsdLook(
              PlayerMetrics(
                device: device,
                window: window,
                textScaler: TextScaler.linear(text),
              ),
              scale: 1,
              measure: OsdTextMeasurer.loaded!,
              direction: language == 'ar'
                  ? TextDirection.rtl
                  : TextDirection.ltr,
            );
            if (words.isPictured &&
                language == 'ar' &&
                scenes.expand((scene) => scene.children).isNotEmpty) {
              await savePair(
                tester,
                '$name ${words.name} $where',
                scenes,
                look,
                of: roomOf(scenes, window),
              );
            }
            faults.addAll([
              for (final fault in readsOtherwise(widgets, scenes, look))
                '${words.name}: $fault',
            ]);
            await tester.pumpWidget(const SizedBox());
            await tester.pump(const Duration(seconds: 5));
          }
          expect(faults.join('\n'), isEmpty);
        });
      }
    }
  }
}
