// What lies over the film on mpv's screen stands where the app's own window has
// it: cards, chips, pills and discs, each drawn both ways from the same model.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, NfMenuAction, NfTheme, showNfMenu;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/domain/playback_value.dart';
import 'package:skystream/features/player/presentation/film_figures.dart';
import 'package:skystream/features/player/presentation/film_prompts.dart';
import 'package:skystream/features/player/presentation/input/player_focus.dart';
import 'package:skystream/features/player/presentation/input/player_readout.dart';
import 'package:skystream/features/player/presentation/osd/feedback_scene.dart';
import 'package:skystream/features/player/presentation/osd/figures_scene.dart';
import 'package:skystream/features/player/presentation/osd/osd_look.dart';
import 'package:skystream/features/player/presentation/osd/osd_menu.dart';
import 'package:skystream/features/player/presentation/osd/osd_parts.dart';
import 'package:skystream/features/player/presentation/osd/prompts_scene.dart';
import 'package:skystream/features/player/presentation/osd/torrent_scene.dart';
import 'package:skystream/features/player/presentation/screen/player_bar_button.dart'
    show barGlyph;
import 'package:skystream/features/player/presentation/screen/player_feedback.dart';
import 'package:skystream/features/player/presentation/screen/player_prompts_view.dart';
import 'package:skystream/features/player/presentation/screen/stats_overlay.dart';
import 'package:skystream/features/player/presentation/screen/torrent_card.dart';
import 'package:skystream/features/player/presentation/view_models/player_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_places.dart';
import 'package:skystream/features/player/presentation/view_models/player_prompts.dart';
import 'package:skystream/features/player/presentation/view_models/player_seek_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/player/presentation/view_models/said_look.dart';
import 'package:skystream/features/player/presentation/view_models/torrent_stats.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/drawn_text.dart';
import '../../support/osd_scene_painter.dart';
import 'panel/osd_panel_picture.dart';

const _windows = {
  DeviceClass.desktop: Size(1440, 810),
  DeviceClass.tv: Size(960, 540),
};
const _locales = [Locale('en'), Locale('ar'), Locale('hi')];

/// [widget] in a window of this kind, and how the scenes for it are drawn.
Future<OsdLook> _show(
  WidgetTester tester,
  Widget widget, {
  required DeviceClass device,
  required Locale locale,
  Size? window,
  double textScale = 1,
}) async {
  final size = window ?? _windows[device]!;
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: NfTheme.build(device: device),
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, navigator) => FocusEngine(child: navigator!),
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: Stack(fit: StackFit.expand, children: [widget]),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return OsdLook(
    PlayerMetrics(
      device: device,
      window: size,
      textScaler: TextScaler.linear(textScale),
    ),
    scale: 1,
    measure: OsdTextMeasurer.loaded!,
    direction: locale.languageCode == 'ar'
        ? TextDirection.rtl
        : TextDirection.ltr,
  );
}

const _next = UpNextPrompt(
  title: 'The Hollow',
  number: 'S1 E4',
  length: '48 min',
  rating: '8.1',
  about: 'They go down the mountain, and find that somebody else did, too.',
);

const _prompts = <String, PlayerPrompt>{
  'the next episode': _next,
  'the next episode that passes some': UpNextPrompt(
    title: 'The Hollow',
    number: 'S1 E9',
    length: '48 min',
    rating: '8.1',
    passes: 'Skips 4 filler episodes',
    about: 'They go down the mountain, and find that somebody else did, too.',
  ),
  'the next episode that waits for a yes': UpNextPrompt(
    title: 'The Hollow',
    counts: false,
  ),
  'the end': EndedPrompt(said: "You've finished Hollow Peak"),
  'the end after a No': EndedPrompt(
    above: 'Hollow Peak',
    said: "You've finished Whiteout",
    next: 'Next S1 E4',
  ),
  'the chip': SkipPrompt(said: 'Skip intro', to: Duration(seconds: 90)),
  'the sign-in of the Wi-Fi': SignInPrompt('Sign in to Wi-Fi'),
  'the chip that goes on': SkipPrompt(
    said: 'Next Episode',
    to: Duration(seconds: 90),
    advances: true,
  ),
};

void main() {
  setUpAll(() async {
    await loadAppTestFonts();
    await OsdTextMeasurer.load();
  });

  Future<void> asks(
    WidgetTester tester,
    PlayerPrompt prompt, {
    required DeviceClass device,
    required Locale locale,
    ChromeMode mode = ChromeMode.hidden,
    Size? window,
    double textScale = 1,
    void Function(List<OsdScene> scenes)? onDrawn,
    String? picture,
  }) async {
    final focus = PlayerFocus();
    final prompts = FilmPrompts(
      playback: ValueNotifier(
        const PlaybackValue(phase: PlaybackPhase.playing),
      ),
      focus: focus,
      device: () => device,
      onAnswer: (_) {},
      onChip: () {},
    )..ask(prompt, null);
    final look = await _show(
      tester,
      PlayerPrompts(
        device: device,
        prompts: prompts,
        mode: ValueNotifier(mode),
        focus: focus,
      ),
      device: device,
      locale: locale,
      window: window,
      textScale: textScale,
    );
    final l10n = lookupAppLocalizations(locale);
    const touch = OsdTouch();
    final bars = mode != ChromeMode.hidden;
    final scenes = [
      switch (prompt) {
        ChipPrompt() => SkipLayout(look, prompt, bars: bars).scene(touch),
        UpNextPrompt() => UpNextLayout(
          look,
          prompt,
          l10n,
          bars: bars,
          left: prompts.countdown?.value,
        ).scene(touch),
        EndedPrompt() => endedScene(look, prompt, touch: touch, l10n: l10n),
      },
    ];
    onDrawn?.call(scenes);
    expectDrawnAs(
      tester,
      find.byType(PlayerPrompts),
      scenes,
      OsdTextMeasurer.loaded!,
    );
    if (picture != null) {
      await savePictures(
        tester,
        picture,
        scenes,
        of: roomOf(scenes, tester.view.physicalSize),
      );
    }
    // Each answer is pressed where its button is.
    for (final stop in [
      ...prompt.answers,
      if (prompt is ChipPrompt) PlayerStop.skip,
    ]) {
      final widget = tester.getRect(
        find.byElementPredicate(
          (element) =>
              element.widget is Focus &&
              (element.widget as Focus).focusNode == focus.node(stop),
        ),
      );
      final drawn = scenes
          .expand(partsOf)
          .where((found) => found.$1.id == stop.name)
          .map((found) => (found.$1 as OsdBox).rect.shift(found.$2))
          .single;
      // What lies right below the chip is its own as well.
      final below = stop == PlayerStop.skip
          ? look.metrics.missBelow(widget)
          : 0;
      for (final (at, beside) in [
        (drawn.left, widget.left),
        (drawn.top, widget.top),
        (drawn.right, widget.right),
        (drawn.bottom, widget.bottom + below),
      ]) {
        expect(at, closeTo(beside, 1.5), reason: '$stop: $drawn and $widget');
      }
    }
    await tester.pumpWidget(const SizedBox());
    prompts.dispose();
    focus.dispose();
  }

  testWidgets(
    'the card of the next episode in a low window, a narrow one and in '
    'large text',
    (tester) async {
      for (final (name, window, textScale) in const [
        ('low', Size(720, 300), 1.0),
        ('narrow', Size(360, 640), 1.0),
        ('large', Size(1440, 810), 2.0),
        ('narrow and large', Size(360, 640), 2.0),
      ]) {
        for (final locale in _locales) {
          await asks(
            tester,
            _next,
            device: DeviceClass.desktop,
            locale: locale,
            mode: ChromeMode.full,
            window: window,
            textScale: textScale,
            picture: 'card $name ${locale.languageCode}',
          );
        }
      }
    },
  );

  test('"Play now" fills from the start of its line as the time goes', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    for (final (direction, device) in const [
      (TextDirection.ltr, DeviceClass.desktop),
      (TextDirection.rtl, DeviceClass.desktop),
      (TextDirection.ltr, DeviceClass.tv),
    ]) {
      final look = OsdLook(
        PlayerMetrics(device: device, window: _windows[device]!),
        scale: 1,
        measure: OsdTextMeasurer.loaded!,
        direction: direction,
      );
      for (final (left, share) in const [(15, 0.0), (9, 0.4), (null, 1.0)]) {
        final card = UpNextLayout(look, _next, l10n, bars: false, left: left);
        final parts = card.scene(const OsdTouch()).children;
        final button = parts
            .whereType<OsdBox>()
            .singleWhere((box) => box.id == PlayerStop.playNext.name)
            .rect;
        final light = device == DeviceClass.tv
            ? look.metrics.nextGoneQuiet
            : look.metrics.nextGone;
        final gone = [
          for (final part in parts)
            if (part case OsdBox(:final fill, :final rect) when fill == light)
              rect
            else if (part
                case OsdGroup(:final clip?, children: [OsdBox(:final fill)])
                when fill == light)
              clip,
        ];
        final reason = '$direction ${device.name} $left';
        if (share == 0) {
          expect(gone, isEmpty, reason: reason);
          continue;
        }
        expect(
          gone.single.width,
          closeTo(button.width * share, 1),
          reason: reason,
        );
        expect(
          direction == TextDirection.ltr ? gone.single.left : gone.single.right,
          direction == TextDirection.ltr ? button.left : button.right,
          reason: reason,
        );
      }
    }
  });

  for (final device in _windows.keys) {
    for (final locale in _locales) {
      final where = '${device.name}, ${locale.languageCode}';
      for (final MapEntry(key: name, value: asked) in _prompts.entries) {
        testWidgets('$name ($where)', (tester) async {
          await asks(tester, asked, device: device, locale: locale);
          await asks(
            tester,
            asked,
            device: device,
            locale: locale,
            mode: ChromeMode.full,
            picture: 'card $name $where',
          );
        });
      }

      testWidgets('what the player says ($where)', (tester) async {
        final l10n = lookupAppLocalizations(locale);
        final bar = SeekBarModel(
          value: const PlaybackValue(
            position: Duration(minutes: 30),
            duration: Duration(hours: 1),
          ),
          facts: SeekFacts(device: device),
        );
        var number = 0;
        for (final said in const [
          SaidSeek(Duration(seconds: 20)),
          SaidSeek(Duration(seconds: -10)),
          SaidVolume(65),
          SaidVolume(130),
          SaidVolume(0),
          SaidRate(1.5),
          SaidRate(2, held: true),
          SaidSubtitleDelay(Duration(milliseconds: -50)),
          SaidTrack('English', audio: false),
          SaidTrack(null, audio: false),
        ]) {
          for (final mode in [ChromeMode.hidden, ChromeMode.full]) {
            final readout = PlayerReadout()..say(said, going: true);
            final look = await _show(
              tester,
              PlayerFeedback(
                device: device,
                readout: readout,
                mode: ValueNotifier(mode),
                seekBar: ValueNotifier(bar),
                maxVolume: 200,
              ),
              device: device,
              locale: locale,
            );
            final bars = mode != ChromeMode.hidden;
            final scenes = [
              feedbackScene(
                look,
                SaidLook.of(
                  said,
                  l10n: l10n,
                  seekBar: bar,
                  maxVolume: 200,
                  bars: bars,
                ),
                titleUp: mode == ChromeMode.full,
              ),
            ];
            expectDrawnAs(
              tester,
              find.byType(PlayerFeedback),
              scenes,
              OsdTextMeasurer.loaded!,
            );
            if (!bars) {
              await savePictures(
                tester,
                'said ${number++} $where',
                scenes,
                of: roomOf(scenes, tester.view.physicalSize),
              );
            }
            await tester.pumpWidget(const SizedBox());
            readout.dispose();
          }
        }
      });

      testWidgets('the engine\'s figures ($where)', (tester) async {
        debugMonotonicMicros = 0;
        addTearDown(() => debugMonotonicMicros = null);
        final engine = FakePlayerEngine();
        final playback = PlaybackNotifier(engine);
        engine
          ..emit(
            const PlayerSnapshot(
              state: PlaybackState.ready,
              clock: PlaybackClock(
                anchor: Duration.zero,
                anchorMicros: 0,
                playing: true,
              ),
              duration: Duration(minutes: 90),
              buffered: Duration(seconds: 42),
              videoWidth: 1920,
              videoHeight: 1080,
            ),
          )
          ..statsNow = PlaybackStats(
            route: 'mpv',
            videoDecoder: 'hevc',
            audioDecoder: 'eac3',
            hardwareVideo: true,
            videoBitrate: 8400000,
            audioBitrate: 640000,
            droppedFrames: 12,
            bufferedBytes: 38 << 20,
            extra: {
              // Longer than a line has room for.
              'video-params': 'yuv420p10 bt.2020-ncl bt.2020 pq limited ' * 2,
              // More than the window has room for.
              for (var i = 0; i < 40; i++) 'property-$i': '$i',
            },
          );
        await tester.pump();
        final look = await _show(
          tester,
          StatsOverlay(device: device, playback: playback),
          device: device,
          locale: locale,
        );
        await tester.pump();
        final figures = FilmFigures(
          playback,
          l10n: () => lookupAppLocalizations(locale),
        )..start();
        await tester.pump();
        expect(figures.value.lines, hasLength(47));
        expectDrawnAs(
          tester,
          find.byType(StatsOverlay),
          [figuresScene(look, figures.value)!],
          OsdTextMeasurer.loaded!,
          // The numbers begin where the longest name ends, so what the two
          // measures differ by adds up.
          by: 2,
        );
        await savePictures(tester, 'figures $where', [
          figuresScene(look, figures.value)!,
        ], of: tester.getRect(find.byType(StatsOverlay)));
        figures.dispose();
        await tester.pumpWidget(const SizedBox());
        playback.dispose();
      });

      testWidgets('the torrent\'s card ($where)', (tester) async {
        for (final (share, noticeUp) in [
          (0.34, false),
          (null, false),
          (0.34, true),
        ]) {
          final stats = TorrentStats(
            name: 'Harbour Lights 1080p',
            speed: '6.4 MB/s',
            peers: '142 / 180',
            amount: '412.0 MB / 1.2 GB',
            share: share,
          );
          final look = await _show(
            tester,
            TorrentCard(
              device: device,
              stats: stats,
              mode: ValueNotifier(ChromeMode.full),
              noticeUp: noticeUp,
            ),
            device: device,
            locale: locale,
          );
          final scenes = [
            torrentScene(
              look,
              stats,
              lookupAppLocalizations(locale),
              discsUp: true,
              noticeUp: noticeUp,
            )!,
          ];
          expectDrawnAs(
            tester,
            find.byType(TorrentCard),
            scenes,
            OsdTextMeasurer.loaded!,
          );
          await savePictures(
            tester,
            'torrent ${share == null ? 'without' : 'with'} its share '
            '${noticeUp ? 'under a notice ' : ''}$where',
            scenes,
            of: roomOf(scenes, tester.view.physicalSize),
          );
        }
      });
    }
  }

  testWidgets('in Arabic the torrent\'s card holds its figures together, and '
      'the name', (tester) async {
    const device = DeviceClass.desktop;
    const locale = Locale('ar');
    const stats = TorrentStats(
      name: '[Harbour] Lights 01 [1080p]',
      speed: '6.4 MB/s',
      peers: '142 / 180',
      amount: '412.0 MB / 1.2 GB',
      share: 0.34,
    );
    final look = await _show(
      tester,
      TorrentCard(
        device: device,
        stats: stats,
        mode: ValueNotifier(ChromeMode.full),
      ),
      device: device,
      locale: locale,
    );
    final scene = torrentScene(
      look,
      stats,
      lookupAppLocalizations(locale),
      discsUp: false,
      noticeUp: false,
    )!;
    // Letter for letter, with the marks that hold a text together: where the
    // scene puts its texts is measured above, without them.
    final drawn = [
      for (final part in scene.children)
        if (part case OsdText(:final text)) text,
    ];
    final shown = [
      for (final line in tester.widgetList<RichText>(
        find.descendant(
          of: find.byType(TorrentCard),
          matching: find.byType(RichText),
        ),
      ))
        line.text.toPlainText(),
    ];
    for (final said in [stats.name, stats.speed, stats.peers, stats.amount]) {
      final here = shown.singleWhere((text) => text.contains(said));
      expect(here, isNot(said), reason: 'nothing holds it together');
      expect(drawn, contains(here));
      expect(
        drawnText(tester, find.text(here, findRichText: true).first),
        said,
      );
    }
  });

  for (final locale in _locales) {
    // In the middle, and at either side with no room beside it.
    for (final x in const [700.0, 34.0, 1358.0]) {
      testWidgets('the menu behind "More" (${locale.languageCode}, $x)', (
        tester,
      ) async {
        final anchor = Rect.fromLTWH(x, 734, 48, 48);
        final rows = [
          const BarButton(
            id: PlayerStop.volume,
            icon: BarIcon.volume,
            label: 'Volume',
          ),
          const BarButton(
            id: PlayerStop.speed,
            icon: BarIcon.speed,
            label: 'Speed: 1.25x',
            on: true,
          ),
        ];
        final page = GlobalKey();
        final look = await _show(
          tester,
          SizedBox(key: page),
          device: DeviceClass.desktop,
          locale: locale,
        );
        final picked = showNfMenu<PlayerStop>(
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
        );
        await tester.pumpAndSettle();
        final list = find.byWidgetPredicate(
          (widget) => '${widget.runtimeType}'.startsWith('NfMenuList<'),
        );
        final menu = OsdMenu(onFilmKey: (_, _, _) {});
        final drawn = menu.open(rows, anchor: (_) => anchor);
        final scenes = [menu.scene(look)!];
        expectDrawnAs(tester, list, scenes, OsdTextMeasurer.loaded!);
        await savePictures(
          tester,
          'menu ${locale.languageCode} ${x.toInt()}',
          scenes,
          of: roomOf(scenes, tester.view.physicalSize),
        );
        await tester.tap(find.text('Volume'));
        await tester.pumpAndSettle();
        menu.close(PlayerStop.volume);
        expect(await picked, await drawn);
        menu.dispose();
      });
    }
  }

  testWidgets('a name with no room is cut where it is drawn', (tester) async {
    final measure = OsdTextMeasurer.loaded!;
    const names = {
      'hi': 'अंतरराष्ट्रीय क्षितिज के उस पार की लंबी यात्रा और उसकी कहानी',
      'kn': 'ಕ್ಷಿತಿಜದಾಚೆಗಿನ ಅಂತರರಾಷ್ಟ್ರೀಯ ಪ್ರಯಾಣದ ದೀರ್ಘ ಕಥೆ ಮತ್ತು ಅದರ ಅಂತ್ಯ',
      'ar': 'رحلة طويلة إلى ما وراء الأفق وحكايتها التي لا تنتهي أبدا',
      'en': 'A long journey beyond the horizon, and the story of its end',
    };
    for (final MapEntry(key: language, value: name) in names.entries) {
      final look = await _show(
        tester,
        const SizedBox(),
        device: DeviceClass.desktop,
        locale: Locale(language),
        window: const Size(400, 300),
      );
      final menu = OsdMenu(onFilmKey: (_, _, _) {});
      unawaited(
        menu.open([
          BarButton(id: PlayerStop.speed, icon: BarIcon.speed, label: name),
        ], anchor: (_) => const Rect.fromLTWH(300, 230, 48, 48)),
      );
      final parts = partsOf(menu.scene(look)!).map((found) => found.$1);
      final text = parts.whereType<OsdText>().single;
      final line = linesOf(text, measure).single;
      final shown = line.map((run) => run.text).join();
      expect(shown, endsWith('…'), reason: language);
      expect(name, startsWith(shown.substring(0, shown.length - 1).trim()));
      final width = lineWidth(text, line, measure);
      expect(width, lessThanOrEqualTo(text.width!), reason: language);
      expect(width, greaterThan(text.width! * 0.8), reason: language);
      menu.dispose();
    }
  });

  testWidgets('the menu shows as many rows as a low window holds, and goes '
      'along the others', (tester) async {
    final look = await _show(
      tester,
      const SizedBox(),
      device: DeviceClass.desktop,
      locale: const Locale('en'),
      window: const Size(400, 225),
    );
    final menu = OsdMenu(onFilmKey: (_, _, _) {});
    final picked = menu.open([
      for (var i = 0; i < 7; i++)
        BarButton(id: PlayerStop.speed, icon: BarIcon.speed, label: 'Row $i'),
    ], anchor: (_) => const Rect.fromLTWH(300, 160, 48, 48));
    final room = (Offset.zero & const Size(400, 225)).deflate(12);
    List<String> rows() {
      final parts = partsOf(menu.scene(look)!).toList();
      for (final (part, offset) in parts) {
        if (part is! OsdBox) continue;
        final rect = part.rect.shift(offset);
        expect(room.expandToInclude(rect), room, reason: '$part');
      }
      return [
        for (final (part, _) in parts)
          if (part is OsdText) part.text,
      ];
    }

    expect(rows(), ['Row 0', 'Row 1', 'Row 2', 'Row 3']);
    void press(String name) =>
        menu.on(OsdKeyEvent(OsdKey(name, OsdKeyPhase.down)));
    for (var i = 0; i < 6; i++) {
      press('DOWN');
    }
    expect(rows(), ['Row 2', 'Row 3', 'Row 4', 'Row 5']);
    const over = (null, Offset(300, 100), null);
    menu.on(OsdWheel(over.$1, over.$2, over.$3, 'WHEEL_DOWN'));
    menu.on(OsdWheel(over.$1, over.$2, over.$3, 'WHEEL_DOWN'));
    expect(rows(), ['Row 3', 'Row 4', 'Row 5', 'Row 6']);
    menu.on(OsdWheel(over.$1, over.$2, over.$3, 'WHEEL_UP'));
    expect(rows().first, 'Row 2');
    press('ESC');
    expect(await picked, isNull);
    menu.dispose();
  });

  testWidgets('the cards in a small window and with large letters', (
    tester,
  ) async {
    for (final asked in _prompts.values) {
      for (final (window, textScale) in const [
        (Size(420, 700), 1.0),
        (Size(1440, 810), 1.6),
      ]) {
        await asks(
          tester,
          asked,
          device: DeviceClass.desktop,
          locale: const Locale('en'),
          window: window,
          textScale: textScale,
        );
      }
    }
  });

  testWidgets(
    'the next episode where the app\'s card scrolls says only what is '
    'whole',
    (tester) async {
      for (final (window, textScale, says) in const [
        (Size(640, 295), 1.0, ['Next episode in 9 s', 'The Hollow']),
        (Size(420, 270), 1.0, ['Next episode in 9 s']),
        (Size(280, 200), 1.0, <String>[]),
        (Size(420, 270), 2.0, <String>[]),
      ]) {
        final look = await _show(
          tester,
          const SizedBox(),
          device: DeviceClass.desktop,
          locale: const Locale('en'),
          window: window,
          textScale: textScale,
        );
        final card = UpNextLayout(
          look,
          _next,
          lookupAppLocalizations(const Locale('en')),
          bars: true,
          left: 9,
        );
        expect(
          [
            for (final (part, _) in partsOf(card.scene(const OsdTouch())))
              if (part is OsdText) part.text,
          ],
          [...says, 'Play now', 'Cancel'],
          reason: '$window, $textScale',
        );
        expect(card.place.bottom, lessThan(look.metrics.seekTrack.top));
        expect(card.place.top, greaterThan(0));
      }
    },
  );

  // From step to step the card says less.
  for (final locale in _locales) {
    testWidgets('the next episode in a low window (${locale.languageCode})', (
      tester,
    ) async {
      final said = <String>{};
      for (final (device, window, textScale) in const [
        (DeviceClass.desktop, Size(900, 435), 1.0),
        (DeviceClass.desktop, Size(900, 375), 1.0),
        (DeviceClass.desktop, Size(900, 335), 1.0),
        (DeviceClass.desktop, Size(640, 355), 1.3),
        (DeviceClass.desktop, Size(640, 295), 1.0),
        (DeviceClass.tv, Size(960, 540), 1.3),
        (DeviceClass.tv, Size(960, 540), 2.0),
      ]) {
        for (final prompt in const [
          _next,
          UpNextPrompt(title: 'The Hollow', number: 'S1 E4', counts: false),
        ]) {
          await asks(
            tester,
            prompt,
            device: device,
            locale: locale,
            window: window,
            textScale: textScale,
            onDrawn: (scenes) => said.add(
              [
                for (final (part, _) in scenes.expand(partsOf))
                  if (part is OsdText) part.text,
              ].join('|'),
            ),
          );
        }
      }
      expect(said.length, greaterThan(3));
    });
  }
}
