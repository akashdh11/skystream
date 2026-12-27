// The controls in mpv's own window do what the widgets do: every button by the
// mouse, the keys by mpv's names, and the window's own buttons.

import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/painting.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfToast, NfToastKind;
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/desktop/window_strip.dart';
import 'package:skystream/common/tracking/sync_progress_item.dart';
import 'package:skystream/common/tracking/watch_tracker.dart';
import 'package:skystream/core/storage/history_repository.dart';
import 'package:skystream/features/player/application/panel_data.dart';
import 'package:skystream/features/player/application/player_controller.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart';
import 'package:skystream/features/player/data/player_platform_service.dart';
import 'package:skystream/features/player/presentation/film_controls.dart';
import 'package:skystream/features/player/presentation/input/player_input.dart'
    show PlayerInput;
import 'package:skystream/features/player/presentation/input/player_readout.dart';
import 'package:skystream/features/player/presentation/osd/lines_scene.dart'
    show LinesAside, noLinesAside;
import 'package:skystream/features/player/presentation/osd/osd_film.dart';
import 'package:skystream/features/player/presentation/osd/osd_focus.dart';
import 'package:skystream/features/player/presentation/osd/osd_hands.dart';
import 'package:skystream/features/player/presentation/osd/osd_host.dart';
import 'package:skystream/features/player/presentation/osd/prompts_scene.dart'
    show osdCard;
import 'package:skystream/features/player/presentation/osd/window_corner.dart';
import 'package:skystream/features/player/presentation/screen/panel/panel_host.dart'
    show PanelParts;
import 'package:skystream/features/player/presentation/view_models/player_dial.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_prompts.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/skip/data/skip_service.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../../../support/fake_watch_tracker.dart';
import '../../support/film_session.dart';
import '../../support/neutral_player_harness.dart';
import '../../support/osd_corner.dart';
import '../../support/osd_panel_app.dart';
import '../../support/osd_scene_painter.dart';
import '../../vlc_screen_harness.dart';

final _l10n = AppLocalizationsEn();

const _screen = Size(1440, 810);

/// Where every title was left.
class _LeftAt extends NoHistory {
  _LeftAt(this.place);

  final Duration place;

  @override
  ({int positionMs, int durationMs, int updatedAtMs})? placeOf(
    MultimediaItem item, [
    Episode? episode,
  ]) => (
    positionMs: place.inMilliseconds,
    durationMs: filmLength.inMilliseconds,
    updatedAtMs: 0,
  );
}

/// A minute of intro, from 1:00 to 2:00.
final _intro = SkipSegment(startTime: 60, endTime: 120, type: SkipType.intro);

/// A film in a window of mpv's, which is a fake.
class _Film extends FilmSession implements ControlsWindow {
  _Film(
    super.form, {
    super.episode,
    super.segments,
    super.served,
    this.titleBar = true,
    this.hasPanel = false,
    this.locale = const Locale('en'),
    this.leftAt,
    Future<List<SyncProgressItem>> Function()? elsewhere,
  }) : super(
         overrides: [
           if (elsewhere != null)
             watchTrackerProvider.overrideWithValue(
               FakeWatchTracker()..places = elsewhere,
             ),
           if (leftAt != null)
             historyRepositoryProvider.overrideWithValue(_LeftAt(leftAt)),
         ],
         capabilities: FakePlayerEngine.everything.copyWith(
           controlsDrawnByEngine: true,
           ownsWindow: true,
           pip: false,
         ),
       );

  final bool titleBar;

  /// Whether the panel and the dials open when they are asked for, and aren't
  /// only noted.
  final bool hasPanel;
  final Locale locale;

  /// Where the viewer had left it, if they had.
  final Duration? leftAt;

  /// Whether the bars fade and the panel slides.
  bool moves = false;
  late final TextDirection _direction = locale.languageCode == 'ar'
      ? TextDirection.rtl
      : TextDirection.ltr;
  late final focus = OsdFocus(direction: () => _direction);
  late final FilmControls film;
  late final OsdFilm drawn;
  FakeEngineOsd get osd => engine.osd!;
  FakeEngineWindow get window => engine.window!;

  /// How far off the sides the film's lines were asked to stay, each time that
  /// changed.
  List<LinesAside> get asides {
    final asked = <LinesAside>[];
    for (final call in engine.calls) {
      if (!call.startsWith('insets:')) continue;
      final aside = switch (call.split(':')) {
        [_, _, final left, final right] => (
          left: double.parse(left),
          right: double.parse(right),
        ),
        _ => noLinesAside,
      };
      if (asked.lastOrNull != aside) asked.add(aside);
    }
    return asked;
  }

  /// What the window's own buttons ask of the app.
  final app = StandInApp();

  final opened = <String>[];
  int left = 0;

  Future<void> show(WidgetTester tester) async {
    window.hasTitleBar = titleBar;
    make();
    leftAt == null ? await play(tester) : await play(tester, from: leftAt!);
    osd.resize(_screen);
    final l10n = lookupAppLocalizations(locale);
    film = FilmControls(
      session: session,
      controller: PlayerController(session),
      ui: ui,
      focus: focus,
      window: this,
      l10n: l10n,
      playsNext: () => true,
      setRemaining: (remaining) => opened.add('remaining $remaining'),
      systemVolume: () => volume,
      brightness: QuietBrightness(),
    );
    drawn = OsdFilm(
      film,
      focus,
      osd: osd,
      window: window,
      app: app,
      words: (
        l10n: l10n,
        back: 'Back',
        direction: _direction,
        scaler: TextScaler.noScaling,
      ),
      moves: (_) => moves,
    );
    ui.chrome.poke();
    await rest(tester);
    window.calls.clear();
    osd.calls.clear();
    engine.calls.removeWhere((call) => call.startsWith('insets:'));
  }

  @override
  Future<void> openPanel(PlayerPanelTab tab) async {
    opened.add('panel ${tab.name}');
    if (!hasPanel) return;
    await drawn.openPanel(
      PanelParts(
        playback: session.playback,
        actions: film.controller,
        data: session.panelData,
      ),
      app: panelAppOf(container),
      tab: tab,
    );
    opened.add('closed');
  }

  @override
  bool get hasRoomBeside => false;
  @override
  Future<void> openParty() async {}

  @override
  Future<void> openDial(PlayerDial dial) async {
    opened.add(dial.shown.value!.title);
    if (!hasPanel) return;
    await drawn.openDial(dial);
    opened.add('closed');
  }

  @override
  void leave() => left++;

  /// What the engine was asked for, but for [insets]: those follow the bars.
  List<String> get calls => [
    for (final call in engine.calls)
      if (!call.startsWith('insets:')) call,
  ];

  /// How far mpv was told to keep its own subtitles from the bottom.
  List<double> get insets => callsOf('insets').map(double.parse).toList();

  Rect? placeOf(String id) => drawn.scenes.values
      .expand(partsOf)
      .where((found) => found.$1.id == id)
      .map((found) => (found.$1 as OsdBox).rect.shift(found.$2))
      .firstOrNull;

  bool shows(String text) => drawn.scenes.values
      .expand(partsOf)
      .any((found) => found.$1 is OsdText && _all(found.$1).contains(text));
  static String _all(OsdPart part) => switch (part) {
    OsdText(:final text, :final more) =>
      text + more.map((span) => span.text).join(),
    _ => '',
  };

  /// Long enough for what is drawn 30 times a second, and for no second click.
  Future<void> rest(WidgetTester tester) =>
      tester.pump(const Duration(milliseconds: 400));

  Future<void> moveTo(WidgetTester tester, Offset at) async {
    osd.move(at.dx, at.dy);
    await tester.pump(const Duration(milliseconds: 40));
  }

  Future<void> clickAt(WidgetTester tester, Offset at) async {
    await moveTo(tester, at);
    osd.press('MBTN_LEFT');
    await tester.idle();
  }

  /// The second press of two, as mpv tells it.
  Future<void> clickAgain(WidgetTester tester) async {
    osd
      ..down('MBTN_LEFT')
      ..press('MBTN_LEFT_DBL')
      ..up('MBTN_LEFT');
    await tester.idle();
  }

  Future<void> click(WidgetTester tester, String id) async {
    final place = placeOf(id);
    expect(place, isNotNull, reason: '$id is on the screen');
    await clickAt(tester, place!.center);
    await rest(tester);
  }

  Future<void> key(WidgetTester tester, String key) async {
    osd.press(key);
    await tester.idle();
    await tester.pump(const Duration(milliseconds: 40));
  }

  Future<void> hide(WidgetTester tester) async {
    osd.leave();
    await tester.pump(const Duration(seconds: 4));
    await rest(tester);
    expect(film.mode.value, ChromeMode.hidden);
    expect(osd.layers, isEmpty);
  }

  Future<void> close(WidgetTester tester) async {
    drawn.dispose();
    expect(osd.layers, isEmpty);
    film.dispose();
    focus.dispose();
    await dispose(tester);
  }
}

void _test(
  String name,
  _Film Function() make,
  Future<void> Function(WidgetTester tester, _Film film) body, {
  TestVariant<Object?> on = const DefaultTestVariant(),
}) => testWidgets(name, variant: on, (tester) async {
  final film = make();
  await film.show(tester);
  await body(tester, film);
  await film.close(tester);
  expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
});

_Film _desktop() => _Film(PlayerFormFactor.desktop);
_Film _tv() => _Film(PlayerFormFactor.tv);
_Film _panelled() => _Film(PlayerFormFactor.desktop, hasPanel: true);
_Film _bare() => _Film(PlayerFormFactor.desktop, titleBar: false);

/// The two that draw no title bar.
const _both = TargetPlatformVariant({
  TargetPlatform.windows,
  TargetPlatform.linux,
});

const _picture = Offset(720, 400);

/// Where another device has left the film: at 70 % of it.
final _elsewhere = SyncProgressItem(
  title: 'Harbour Lights',
  progressPercentage: 70,
  pausedAt: DateTime(2026),
  type: MultimediaContentType.movie,
);

/// A subtitle of two parts, a line in each. The second never comes.
Future<List<int>?> _halfASubtitle(
  Uri url,
  Map<String, String>? headers,
) async => switch (url.pathSegments.last) {
  'index.m3u8' => utf8.encode(
    '#EXTM3U\n#EXT-X-TARGETDURATION:10\n'
    '#EXTINF:10,\n0.vtt\n#EXTINF:10,\n1.vtt\n#EXT-X-ENDLIST\n',
  ),
  '0.vtt' => utf8.encode(
    'WEBVTT\n\n00:01.000 --> 00:04.000\nStill <i>here</i>\n',
  ),
  _ => null,
};

void main() {
  setUpAll(OsdTextMeasurer.load);
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  group('a click', () {
    _test('on each button calls what the widget calls', _desktop, (
      tester,
      film,
    ) async {
      await film.click(tester, PlayerStop.playPause.name);
      expect(film.calls, contains('pause'));
      await film.click(tester, PlayerStop.playPause.name);
      expect(film.calls, contains('play'));
      await film.click(tester, PlayerStop.clock.name);
      await film.click(tester, PlayerStop.options.name);
      await film.click(tester, PlayerStop.volume.name);
      await film.click(tester, PlayerStop.speed.name);
      expect(film.opened, [
        'remaining true',
        'panel sources',
        'Volume',
        _l10n.playbackSpeed,
      ]);
      await film.click(tester, PlayerStop.fullscreen.name);
      expect(film.window.calls, ['fullscreen:true']);
      await film.click(tester, PlayerStop.back.name);
      expect(film.left, 1);
    });

    _test(
      'on the picture pauses at once, and the second one takes that back '
      'for the full screen',
      _desktop,
      (tester, film) async {
        await film.clickAt(tester, _picture);
        expect(film.calls, ['pause']);
        await film.clickAgain(tester);
        expect(film.calls, ['pause', 'play']);
        await film.rest(tester);
        expect(film.window.calls, ['fullscreen:true']);
      },
    );

    _test('that is held plays at double speed, and is no click', _desktop, (
      tester,
      film,
    ) async {
      await film.moveTo(tester, _picture);
      film.osd.down('MBTN_LEFT');
      await tester.pump(const Duration(milliseconds: 600));
      expect(film.rates, ['2.0']);
      expect(film.shows('2x'), isTrue);
      film.osd.up('MBTN_LEFT');
      await tester.idle();
      expect(film.rates, ['2.0', '1.0']);
      expect(film.calls, isNot(contains('pause')));
    });

    _test('on the seek bar goes there, and a drag shows where', _desktop, (
      tester,
      film,
    ) async {
      final bar = film.placeOf(PlayerStop.seekBar.name)!;
      await film.click(tester, PlayerStop.seekBar.name);
      final middle = filmLength.inMilliseconds / 2;
      expect(
        double.parse(film.seeks.single.split(':').first),
        closeTo(middle, middle / 50),
      );
      await film.moveTo(tester, bar.center);
      film.osd.down('MBTN_LEFT');
      await film.moveTo(tester, bar.centerRight - Offset(bar.width / 4, 0));
      await film.moveTo(tester, bar.centerRight - Offset(bar.width / 4, 60));
      expect(film.film.seekBar.value.scrub.on, isTrue);
      expect(film.seeks, hasLength(greaterThanOrEqualTo(1)));
      film.osd.up('MBTN_LEFT');
      await film.rest(tester);
      expect(film.film.seekBar.value.scrub.on, isFalse);
      expect(
        double.parse(film.seeks.last.split(':').first),
        closeTo(middle * 1.5, middle / 25),
      );
    });

    _test('beside a button leaves it alone', _desktop, (tester, film) async {
      final button = film.placeOf(PlayerStop.playPause.name)!;
      await film.moveTo(tester, button.center);
      film.osd.down('MBTN_LEFT');
      await film.moveTo(tester, _picture);
      film.osd.up('MBTN_LEFT');
      await film.rest(tester);
      expect(film.calls, isEmpty);
    });
  });

  group('the mouse', () {
    _test(
      'brings the controls by moving, and keeps them by resting on them',
      () => _desktop(),
      (tester, film) async {
        await film.hide(tester);
        expect(film.osd.calls.last, 'pointer:0');
        await film.moveTo(tester, _picture);
        await film.rest(tester);
        expect(film.film.mode.value, ChromeMode.full);
        expect(film.osd.calls.last, 'pointer:never');
        await film.moveTo(
          tester,
          film.placeOf(PlayerStop.playPause.name)!.center,
        );
        await tester.pump(const Duration(seconds: 10));
        expect(film.film.mode.value, ChromeMode.full);
        await film.hide(tester);
      },
    );

    _test('is told the name of what it rests on', _desktop, (
      tester,
      film,
    ) async {
      await film.moveTo(
        tester,
        film.placeOf(PlayerStop.fullscreen.name)!.center,
      );
      expect(film.shows('Fullscreen'), isFalse);
      await tester.pump(OsdHands.namesAfter);
      expect(film.drawn.scenes[OsdLayer.tip], isNotNull);
      await film.moveTo(tester, _picture);
      expect(film.drawn.scenes[OsdLayer.tip], isNull);
    });

    _test('turns the volume with its wheel, and seeks over the bar', _desktop, (
      tester,
      film,
    ) async {
      await film.moveTo(tester, _picture);
      film.osd.press('WHEEL_DOWN');
      await tester.idle();
      expect(film.calls, ['volume:0.95']);
      expect(film.film.readout.value, const SaidVolume(95));
      film.osd.press('Shift+WHEEL_UP');
      await film.rest(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(film.seeks, hasLength(1));
      await seekArrives(tester, film.engine);
      await film.moveTo(tester, film.placeOf(PlayerStop.seekBar.name)!.center);
      film.osd.press('WHEEL_UP');
      await tester.pump(const Duration(seconds: 1));
      expect(film.seeks, hasLength(2));
      expect(film.engine.calls.where((it) => it.startsWith('volume')), [
        'volume:0.95',
      ]);
    });

    _test('goes back with its own button for that', _desktop, (
      tester,
      film,
    ) async {
      film.osd.press('MBTN_BACK');
      await tester.idle();
      expect(film.left, 1);
    });
  });

  group('the keys', () {
    _test('do what they do in the app\'s window', _desktop, (
      tester,
      film,
    ) async {
      await film.hide(tester);
      for (final (key, call, said) in [
        ('UP', 'volume:1.05', const SaidVolume(105)),
        ('VOLUME_DOWN', 'volume:1.0', const SaidVolume(100)),
        ('m', 'volume:0.0', const SaidVolume(0)),
        (']', 'rate:1.1', const SaidRate(1.1)),
        ('=', 'rate:1.0', const SaidRate(1)),
        ('k', 'pause', null),
        ('PLAY', 'play', null),
      ]) {
        await film.key(tester, key);
        expect(film.calls.last, call, reason: key);
        if (said != null) expect(film.film.readout.value, said, reason: key);
      }
      film.engine.calls.clear();
      await film.key(tester, 'RIGHT');
      await tester.pump(const Duration(seconds: 1));
      expect(film.seeks, hasLength(1));
      await film.key(tester, 'o');
      expect(film.opened, ['panel sources']);
      await film.key(tester, 'ESC');
      expect(film.left, 1);
    });

    _test('Space held plays at double speed, and pressed it pauses', _desktop, (
      tester,
      film,
    ) async {
      film.osd.down('SPACE');
      await tester.idle();
      expect(film.calls, isEmpty);
      film.osd
        ..repeat('SPACE')
        ..repeat('SPACE');
      await tester.idle();
      expect(film.calls, ['rate:2.0']);
      film.osd.up('SPACE');
      await tester.idle();
      expect(film.calls, ['rate:2.0', 'rate:1.0']);
      film.engine.calls.clear();
      await film.key(tester, 'SPACE');
      expect(film.calls, ['pause']);
    });

    _test('Tab goes round, and Enter presses what it is at', _desktop, (
      tester,
      film,
    ) async {
      expect(film.focus.at, isNull);
      await film.key(tester, 'TAB');
      expect(film.focus.at, PlayerStop.back);
      await film.key(tester, 'TAB');
      expect(film.focus.at, PlayerStop.seekBar);
      await film.key(tester, 'TAB');
      expect(film.focus.at, PlayerStop.playPause);
      await film.key(tester, 'Shift+TAB');
      expect(film.focus.at, PlayerStop.seekBar);
      await film.key(tester, 'TAB');
      await film.key(tester, 'ENTER');
      expect(film.calls, ['pause']);
      expect(film.drawn.scenes[OsdLayer.tip], isNotNull, reason: 'its name');
      await film.key(tester, 'ESC');
      expect(film.focus.at, isNull);
      expect(film.left, 0);
    });

    _test('a key that is down on a button keeps the controls', _desktop, (
      tester,
      film,
    ) async {
      await film.key(tester, 'TAB');
      film.osd.down('RIGHT');
      await tester.pump(const Duration(seconds: 6));
      expect(film.film.mode.value, ChromeMode.full);
      film.osd.up('RIGHT');
      await tester.pump(const Duration(seconds: 6));
      expect(film.film.mode.value, ChromeMode.hidden);
    });

    _test(
      'of a remote were on their way to the list, just after the picture',
      _tv,
      (tester, film) async {
        // 400 ms have gone since the film came up.
        await film.key(tester, 'ENTER');
        expect(film.calls, isEmpty);
        await tester.pump(const Duration(milliseconds: 100));
        await film.key(tester, 'ENTER');
        expect(film.calls, ['pause']);
      },
    );

    _test('of a remote move with the arrows', _tv, (tester, film) async {
      await film.hide(tester);
      await film.key(tester, 'UP');
      expect(film.film.mode.value, ChromeMode.full);
      expect(film.calls, isEmpty);
      expect(film.focus.at, PlayerStop.playPause);
      await film.key(tester, 'RIGHT');
      expect(film.focus.at, isNot(PlayerStop.playPause));
      expect(film.focus.at, isNotNull);
      // At once, and they don't come back as it is let go.
      film.osd.down('ESC');
      await tester.idle();
      expect(film.film.mode.value, ChromeMode.hidden);
      film.osd.up('ESC');
      await film.rest(tester);
      expect(film.film.mode.value, ChromeMode.hidden);
      expect(film.left, 0);
      await tester.pump(const Duration(seconds: 1));
      await film.key(tester, 'ESC');
      expect(film.left, 1);
    });
  });

  group('the menu behind "More"', () {
    Future<void> narrow(WidgetTester tester, _Film film) async {
      film.osd.resize(const Size(400, 300));
      await film.rest(tester);
      expect(film.placeOf(PlayerStop.more.name), isNotNull);
    }

    _test('holds what has no room, and does it', _desktop, (
      tester,
      film,
    ) async {
      expect(film.placeOf(PlayerStop.more.name), isNull);
      await narrow(tester, film);
      await film.click(tester, PlayerStop.more.name);
      expect(film.drawn.scenes[OsdLayer.menu], isNotNull);
      // It keeps the controls for as long as it is open.
      await tester.pump(const Duration(seconds: 10));
      expect(film.film.mode.value, ChromeMode.full);
      // The rest of the screen waits for it.
      await film.clickAt(tester, const Offset(20, 120));
      await film.rest(tester);
      expect(film.drawn.scenes[OsdLayer.menu], isNull);
      expect(film.calls, isEmpty);

      await film.click(tester, PlayerStop.more.name);
      await film.click(tester, 'menu.0');
      expect(film.drawn.scenes[OsdLayer.menu], isNull);
      expect(film.opened.length + film.calls.length, greaterThan(0));
    });

    _test('goes by the keys too, and closes with the controls', _desktop, (
      tester,
      film,
    ) async {
      await narrow(tester, film);
      while (film.focus.at != PlayerStop.more) {
        await film.key(tester, 'TAB');
      }
      await film.key(tester, 'ENTER');
      expect(film.drawn.scenes[OsdLayer.menu], isNotNull);
      await film.key(tester, 'DOWN');
      // As the panel does, it leaves the film's own keys to the film.
      await film.key(tester, 'PLAYPAUSE');
      expect(film.calls, ['pause']);
      expect(film.drawn.scenes[OsdLayer.menu], isNotNull);
      await film.key(tester, 'ESC');
      expect(film.drawn.scenes[OsdLayer.menu], isNull);
      expect(film.left, 0);
      expect(film.focus.at, PlayerStop.more);
      await film.key(tester, 'ENTER');
      film.osd.resize(_screen);
      await film.rest(tester);
      await film.key(tester, 'ESC');
      expect(film.drawn.scenes[OsdLayer.menu], isNull);
    });
  });

  group('a dial', () {
    _test(
      'stands over its button, keeps the controls, and sets what the film '
      'has',
      _panelled,
      (tester, film) async {
        await film.click(tester, PlayerStop.speed.name);
        final sheet = film.placeOf('dial.ground')!;
        final button = film.placeOf(PlayerStop.speed.name)!;
        expect(sheet.bottom, lessThan(button.top));
        expect(sheet.right, greaterThan(button.center.dx));
        await tester.pump(const Duration(seconds: 10));
        expect(film.film.mode.value, ChromeMode.full);
        expect(film.osd.calls, isNot(contains('pointer:0')));

        await film.click(tester, 'dial.preset.150');
        expect(film.rates, ['1.5']);
        expect(film.shows('1.5x'), isTrue);
        film.osd.press('m');
        await film.rest(tester);
        expect(film.callsOf('volume'), isEmpty, reason: 'the film has no key');
        // A click on the picture only closes it.
        await film.clickAt(tester, _picture);
        await film.rest(tester);
        expect(film.opened, [_l10n.playbackSpeed, 'closed']);
        expect(film.calls, isNot(contains('pause')));
        await film.hide(tester);
      },
    );

    _test(
      'opened by OK shows its focus, and gives it back to its button',
      () {
        return _panelled();
      },
      (tester, film) async {
        while (film.focus.at != PlayerStop.volume) {
          await film.key(tester, 'TAB');
        }
        film.osd.down('ENTER');
        await film.rest(tester);
        expect(film.opened, ['Volume']);
        // The OK that has opened it is still down.
        film.osd
          ..repeat('ENTER')
          ..up('ENTER');
        await film.rest(tester);
        expect(film.callsOf('volume'), isEmpty);
        await film.key(tester, 'ENTER');
        expect(film.callsOf('volume'), ['0.95']);
        await film.key(tester, 'ESC');
        expect(film.opened, ['Volume', 'closed']);
        expect(film.focus.at, PlayerStop.volume);
        expect(film.left, 0);
      },
    );

    _test('goes when there is nothing left to choose', _panelled, (
      tester,
      film,
    ) async {
      await film.click(tester, PlayerStop.speed.name);
      film.engine.changeCapabilities(
        film.engine.capabilities.copyWith(minRate: 1, maxRate: 1),
      );
      await film.rest(tester);
      expect(film.opened, [_l10n.playbackSpeed, 'closed']);
      expect(film.osd.layers.keys, isNot(contains(OsdLayer.dial.index)));
    });

    _test('goes as the player does', _panelled, (tester, film) async {
      await film.click(tester, PlayerStop.speed.name);
      expect(film.osd.layers.keys, contains(OsdLayer.dial.index));
    });
  });

  group('where things may move', () {
    /// The opacity of the least and of the most seen of what [layer] shows.
    Iterable<int> clearnessOf(_Film film, OsdLayer layer) => [
      for (final match in RegExp(
        r'\\1a&H([0-9A-F]{2})&',
      ).allMatches(film.osd.layers[layer.index] ?? ''))
        int.parse(match[1]!, radix: 16),
    ];

    _test('the bars fade', _panelled, (tester, film) async {
      await film.hide(tester);
      film.moves = true;
      film.osd.move(400, 300);
      await tester.pump(const Duration(milliseconds: 5));
      for (final layer in const [OsdLayer.scrims, OsdLayer.buttons]) {
        expect(film.osd.layers.keys, contains(layer.index));
      }
      final first = clearnessOf(film, OsdLayer.buttons).reduce(math.min);
      await tester.pump(const Duration(milliseconds: 100));
      final second = clearnessOf(film, OsdLayer.buttons).reduce(math.min);
      await film.rest(tester);
      await tester.pump(const Duration(milliseconds: 200));
      final last = clearnessOf(film, OsdLayer.buttons).reduce(math.min);
      expect([
        first,
        second,
        last,
      ], [first, second, last]..sort((a, b) => b - a));
      expect(first, greaterThan(150));
      expect(second, inExclusiveRange(0, first));
      expect(last, 0);
    });

    _test(
      'the button that skips fades, and the card of the next episode is there '
      'at once',
      () => _Film(
        PlayerFormFactor.desktop,
        episode: firstEpisode,
        segments: [_intro],
      ),
      (tester, film) async {
        int least() => clearnessOf(film, OsdLayer.prompts).reduce(math.min);
        Future<void> goTo(Duration place) async {
          await report(tester, film.engine, position: place);
          await tester.pump(const Duration(milliseconds: 5));
        }

        await film.hide(tester);
        film.moves = true;
        await goTo(const Duration(seconds: 70));
        expect(least(), greaterThan(150));
        await film.rest(tester);
        final there = least();
        expect(there, lessThan(100));
        while (film.film.prompts.prompt != null) {
          await tester.pump(const Duration(milliseconds: 20));
        }
        await tester.pump(const Duration(milliseconds: 80));
        expect(least(), greaterThan(there));
        await film.rest(tester);
        expect(film.osd.layers, isEmpty);

        // With the controls it goes from its place over the seek bar.
        Iterable<String?> places() =>
            RegExp(r'\\pos\(([^)]*)\)')
                .allMatches(film.osd.layers[OsdLayer.prompts.index]!)
                .map((at) => at[1]);
        film.showControls();
        await film.rest(tester);
        final above = places().toList();
        expect(above, isNotEmpty);
        while (film.film.mode.value != ChromeMode.hidden) {
          await tester.pump(const Duration(milliseconds: 20));
        }
        await tester.pump(const Duration(milliseconds: 80));
        expect(least(), greaterThan(there));
        expect(places(), above);
        await film.rest(tester);
        expect(film.osd.layers, isEmpty);

        await goTo(filmLength - const Duration(seconds: 10));
        expect(least(), 0);
      },
    );

    _test('the panel slides in from its side', _panelled, (tester, film) async {
      double left() {
        final text = film.osd.layers[OsdLayer.panel.index]!;
        return double.parse(RegExp(r'\\pos\((-?[\d.]+)').firstMatch(text)![1]!);
      }

      film
        ..moves = true
        ..osd.press('o');
      await tester.pump(const Duration(milliseconds: 5));
      final first = left();
      await tester.pump(const Duration(milliseconds: 300));
      final last = left();
      expect(first, greaterThan(last));
      film.osd.press('ESC');
      await tester.pump(const Duration(milliseconds: 60));
      expect(left(), greaterThan(last));
      // For the viewer it has gone: the film has the keys again.
      film.engine.calls.clear();
      await film.key(tester, 'm');
      expect(film.calls, isNotEmpty);
      await tester.pump(const Duration(milliseconds: 200));
      expect(film.osd.layers.keys, isNot(contains(OsdLayer.panel.index)));
    });
  });

  group('the options panel', () {
    _test('has the keys, but for those that play the film', _panelled, (
      tester,
      film,
    ) async {
      await film.key(tester, 'o');
      expect(film.opened, ['panel sources']);
      expect(film.osd.layers.keys, contains(OsdLayer.panel.index));
      film.engine.calls.clear();
      await film.key(tester, 'RIGHT');
      await film.key(tester, 'UP');
      await film.key(tester, 'm');
      expect(film.calls, isEmpty);
      await film.key(tester, 'PLAYPAUSE');
      expect(film.calls, ['pause']);
      await film.key(tester, 'ESC');
      expect(film.opened, ['panel sources', 'closed']);
      expect(film.osd.layers.keys, isNot(contains(OsdLayer.panel.index)));
      expect(film.left, 0);
      // And the film has them again.
      film.engine.calls.clear();
      await film.key(tester, 'm');
      expect(film.calls, isNotEmpty);
    });

    _test('the film\'s lines stand beside it while it is up', _panelled, (
      tester,
      film,
    ) async {
      // Of a window of 1440.
      Future<void> resize(Size size) async {
        film.osd.resize(size);
        await tester.pump(const Duration(milliseconds: 40));
      }

      LinesAside beside(double width) => (left: 0, right: 400 / width);

      expect(film.asides, isEmpty);
      await film.key(tester, 'o');
      expect(film.asides.last, beside(1440));
      await resize(const Size(1920, 1080));
      expect(film.asides.last, beside(1920));
      await resize(const Size(1100, 700));
      expect(film.asides.last, beside(1100));
      // Where nobody could read them beside it, and where it comes from below.
      await resize(const Size(620, 900));
      expect(film.asides.last, noLinesAside);
      await resize(const Size(1920, 1080));
      expect(film.asides.last, beside(1920));
      await resize(const Size(590, 800));
      expect(film.asides.last, noLinesAside);
      await resize(_screen);
      expect(film.asides.last, beside(1440));
      await film.key(tester, 'ESC');
      expect(film.asides.last, noLinesAside);
      final asked = film.asides.length;
      await resize(const Size(1920, 1080));
      expect(film.asides, hasLength(asked));
    });

    _test('has the mouse, and a click beside it only closes it', _panelled, (
      tester,
      film,
    ) async {
      await film.key(tester, 'o');
      film.osd.calls.clear();
      await tester.pump(const Duration(seconds: 6));
      expect(film.osd.calls, isNot(contains('pointer:0')));
      film.engine.calls.clear();
      await film.clickAt(tester, _picture);
      await film.rest(tester);
      expect(film.opened, ['panel sources', 'closed']);
      expect(film.calls, isEmpty);
      await film.hide(tester);
      expect(film.osd.calls.last, 'pointer:0');
    });

    _test('ends what is held as it opens', _panelled, (tester, film) async {
      film.osd
        ..down('SPACE')
        ..repeat('SPACE')
        ..repeat('SPACE');
      await tester.idle();
      expect(film.rates, ['2.0']);
      await film.key(tester, 'o');
      expect(film.rates, ['2.0', '1.0']);
      film.osd.up('SPACE');
      await film.key(tester, 'ESC');
      expect(film.rates, ['2.0', '1.0']);
      expect(film.calls, isNot(contains('pause')));
    });

    _test('opened by OK, keeps no controls up after it', _panelled, (
      tester,
      film,
    ) async {
      for (var i = 0; i < 30 && film.focus.at != PlayerStop.options; i++) {
        await film.key(tester, 'TAB');
      }
      expect(film.focus.at, PlayerStop.options);
      // The key comes up when the panel has it.
      film.osd.down('ENTER');
      await film.rest(tester);
      expect(film.opened.last, startsWith('panel'));
      film.osd.up('ENTER');
      await film.key(tester, 'ESC');
      await film.rest(tester);
      expect(film.opened.last, 'closed');
      film.osd.leave();
      await tester.pump(const Duration(seconds: 4));
      await film.rest(tester);
      expect(film.film.mode.value, ChromeMode.hidden);
    });

    _test('gives the focus back to the button that has opened it', _panelled, (
      tester,
      film,
    ) async {
      while (film.focus.at != PlayerStop.options) {
        await film.key(tester, 'TAB');
      }
      await film.key(tester, 'ENTER');
      expect(film.opened, ['panel sources']);
      expect(film.focus.at, isNull);
      await film.key(tester, 'ESC');
      expect(film.opened, ['panel sources', 'closed']);
      expect(film.focus.at, PlayerStop.options);
    });

    _test('goes as the player does', _panelled, (tester, film) async {
      await film.key(tester, 'o');
      expect(film.osd.layers.keys, contains(OsdLayer.panel.index));
    });
  });

  group("the window's own buttons", () {
    const all = {
      ...WindowButton.always,
      WindowButton.pin,
      WindowButton.fullScreen,
    };
    WindowStrip strip() => WindowStrip.here!;

    /// Where each of the buttons that are up is pressed.
    Map<WindowButton, Rect> buttons(_Film film) => {
      for (final button in WindowButton.values)
        button: ?film.placeOf(WindowCorner.idOf(button)),
    };
    Map<WindowButton, Rect> places(
      Set<WindowButton> shown, {
      bool mirrored = false,
    }) => strip()
        .placesIn(_screen.width, mirrored: mirrored, shown: shown)
        .map((button, place) => MapEntry(button, place.target));
    Offset free() => Offset(_screen.width / 2, strip().height / 2);

    _test(
      'stand in the corner as in the app\'s window, and come and go with '
      'the controls',
      _bare,
      on: _both,
      (tester, film) async {
        expect(buttons(film), places(WindowButton.always));
        await film.hide(tester);
        expect(buttons(film), isEmpty);
        await film.moveTo(tester, _picture);
        await film.rest(tester);
        expect(buttons(film), places(WindowButton.always));
      },
    );

    _test(
      'do what they say, and the one that closes ends the app',
      _bare,
      on: _both,
      (tester, film) async {
        String id(WindowButton button) => WindowCorner.idOf(button);
        await film.click(tester, id(WindowButton.minimize));
        await film.click(tester, id(WindowButton.maximize));
        expect(film.window.calls, ['minimize', 'maximized:true']);
        await film.click(tester, id(WindowButton.maximize));
        expect(film.window.calls.last, 'maximized:false');
        expect(film.app.asked, isEmpty);
        await film.click(tester, id(WindowButton.close));
        expect(film.app.asked, ['close the app']);
        expect(film.left, 0, reason: 'to leave the film is what Back does');
        expect(film.calls, isEmpty);
      },
    );

    _test(
      'leave the rest of their strip to move the window, and to maximize it '
      'with two clicks',
      _bare,
      on: _both,
      (tester, film) async {
        await film.moveTo(tester, free());
        film.osd.down('MBTN_LEFT');
        expect(film.window.calls, isEmpty);
        await film.moveTo(tester, free() + const Offset(40, 0));
        expect(film.window.calls, ['drag']);
        film.osd.up('MBTN_LEFT');
        await film.rest(tester);
        await film.moveTo(tester, free());
        film.osd.press('MBTN_LEFT');
        await film.clickAgain(tester);
        await film.rest(tester);
        expect(film.window.calls, ['drag', 'maximized:true']);

        // The title is under it, and is part of the film.
        final title = film.placeOf('ground.title')!;
        expect(title.top, strip().height);
        final under = title.topCenter + const Offset(0, 4);
        await film.moveTo(tester, under);
        film.osd.down('MBTN_LEFT');
        await film.moveTo(tester, under + const Offset(40, 0));
        film.osd.up('MBTN_LEFT');
        await film.rest(tester);
        expect(film.window.calls, ['drag', 'maximized:true']);
        expect(film.calls, isEmpty);
      },
    );

    _test(
      'are five while the mouse is in their strip, which keeps the controls '
      'up',
      _bare,
      on: _both,
      (tester, film) async {
        await film.moveTo(tester, free());
        await film.rest(tester);
        expect(buttons(film), places(all));
        await tester.pump(const Duration(seconds: 10));
        await film.rest(tester);
        expect(buttons(film), places(all));

        await film.click(tester, WindowCorner.idOf(WindowButton.pin));
        await film.click(tester, WindowCorner.idOf(WindowButton.fullScreen));
        expect(film.app.asked, ['pin', 'fullscreen']);

        await film.moveTo(tester, _picture);
        await film.rest(tester);
        expect(buttons(film), places(WindowButton.always));
        await tester.pump(const Duration(seconds: 4));
        await film.rest(tester);
        expect(buttons(film), isEmpty);
      },
    );

    _test(
      'are without a pin where nothing holds a window above the others, and '
      'on a window that fills the screen',
      () => _bare()..app.staysOnTop = null,
      on: _both,
      (tester, film) async {
        await film.moveTo(tester, free());
        await film.rest(tester);
        expect(buttons(film), places({...all}..remove(WindowButton.pin)));
      },
    );

    _test(
      'say their names, and a window that is maximized is restored',
      _bare,
      on: _both,
      (tester, film) async {
        film.window.change(maximized: true);
        await film.rest(tester);
        final place = places(WindowButton.always)[WindowButton.maximize]!;
        await film.moveTo(tester, place.center);
        expect(film.shows(_l10n.windowRestore), isFalse);
        await tester.pump(const Duration(milliseconds: 600));
        await film.rest(tester);
        expect(film.shows(_l10n.windowRestore), isTrue);
        expect(buttons(film), places({...all}..remove(WindowButton.pin)));
        await film.moveTo(tester, _picture);
        await film.rest(tester);
        expect(film.shows(_l10n.windowRestore), isFalse);
      },
    );

    _test(
      'are the system\'s where it draws a title bar, and none in full '
      'screen, where the title goes up to the edge',
      _desktop,
      on: _both,
      (tester, film) async {
        expect(buttons(film), isEmpty);
        final back = film.placeOf(PlayerStop.back.name)!;
        film.window
          ..hasTitleBar = false
          ..change(fullscreen: true);
        await film.rest(tester);
        expect(buttons(film), isEmpty);
        expect(film.placeOf(PlayerStop.back.name), back);
        film.window.change(fullscreen: false);
        await film.rest(tester);
        expect(buttons(film), places(WindowButton.always));
        expect(
          film.placeOf(PlayerStop.back.name)!.top,
          greaterThan(math.max(back.top, strip().height - 1)),
        );
      },
    );

    _test(
      'stand on the other side in Arabic',
      () => _Film(
        PlayerFormFactor.desktop,
        titleBar: false,
        locale: const Locale('ar'),
      ),
      on: _both,
      (tester, film) async {
        expect(buttons(film), places(WindowButton.always, mirrored: true));
        expect(
          film.placeOf(PlayerStop.back.name)!.center.dx,
          greaterThan(_screen.width / 2),
        );
      },
    );

    _test(
      'stay beside an open panel, whose head begins under them, and are '
      'pressed there',
      () => _Film(PlayerFormFactor.desktop, titleBar: false, hasPanel: true),
      on: _both,
      (tester, film) async {
        await film.key(tester, 'o');
        await film.rest(tester);
        await tester.pump(const Duration(seconds: 5));
        await film.rest(tester);
        expect(film.film.mode.value, isNot(ChromeMode.full));
        expect(buttons(film), places(WindowButton.always));
        final head = [
          for (final (part, by) in partsOf(film.drawn.scenes[OsdLayer.panel]!))
            if (part is OsdText) part.at.dy + by.dy,
        ].reduce(math.min);
        expect(head, greaterThanOrEqualTo(strip().height));

        await film.click(tester, WindowCorner.idOf(WindowButton.minimize));
        expect(film.window.calls, ['minimize']);
        expect(film.opened, [
          'panel sources',
        ], reason: 'the panel is still open');
        await film.key(tester, 'ESC');
        await film.rest(tester);
        expect(film.opened, ['panel sources', 'closed']);
      },
    );

    _test(
      'are there without the player\'s, where those have no room',
      _bare,
      on: _both,
      (tester, film) async {
        film.osd.resize(const Size(300, 170));
        await film.rest(tester);
        expect(film.placeOf(PlayerStop.back.name), isNull);
        final close = film.placeOf(WindowCorner.idOf(WindowButton.close))!;
        expect(close.right, 300);
        await film.click(tester, WindowCorner.idOf(WindowButton.close));
        expect(film.app.asked, ['close the app']);
      },
    );

    _test('stay on the card at the end', _bare, on: _both, (
      tester,
      film,
    ) async {
      await film.hide(tester);
      await report(tester, film.engine, position: filmLength);
      film.engine.end();
      await film.rest(tester);
      expect(buttons(film), places(WindowButton.always));
      await film.click(tester, WindowCorner.idOf(WindowButton.close));
      expect(film.app.asked, ['close the app']);
    });
  });

  group('what is asked', () {
    _test(
      'at the end is all there is, with the pointer to answer it',
      _desktop,
      (tester, film) async {
        await film.hide(tester);
        await report(tester, film.engine, position: filmLength);
        film.engine.end();
        await film.rest(tester);
        expect(film.osd.layers.keys, [OsdLayer.prompts.index]);
        expect(film.osd.calls.last, 'pointer:never');
        expect(film.focus.at, PlayerStop.close);
        film.engine.calls.clear();
        // A mouse that moves brings nothing under it.
        await film.moveTo(tester, _picture);
        await film.moveTo(tester, const Offset(30, 30));
        await film.key(tester, 'k');
        expect(film.osd.layers.keys, [OsdLayer.prompts.index]);
        expect(film.calls, isEmpty);
        await film.click(tester, PlayerStop.close.name);
        expect(film.left, 1);
        await film.key(tester, 'ENTER');
        expect(film.left, 2, reason: 'it has the focus');
        expect(film.calls, isEmpty);
        await film.key(tester, 'SPACE');
        expect(film.calls, isNotEmpty, reason: 'it begins again');
      },
    );

    _test(
      'without the controls takes a tap, which brings none',
      () => _Film(
        PlayerFormFactor.desktop,
        episode: firstEpisode,
        segments: [_intro],
      ),
      (tester, film) async {
        await film.hide(tester);
        await report(
          tester,
          film.engine,
          position: const Duration(seconds: 70),
        );
        await film.rest(tester);
        expect(film.film.mode.value, ChromeMode.hidden);
        final chip = film.placeOf(PlayerStop.skip.name)!;
        film.engine.calls.clear();
        // A finger moves the pointer there and presses with one and the same
        // touch.
        film.osd
          ..move(chip.center.dx, chip.center.dy)
          ..press('MBTN_LEFT');
        await film.rest(tester);
        expect(film.calls, contains('seek:120000'));
        expect(film.film.mode.value, ChromeMode.hidden);
      },
    );

    for (final form in const [PlayerFormFactor.desktop, PlayerFormFactor.tv]) {
      _test(
        'to skip goes after ten seconds, and comes back with the controls: '
        '${form.name}',
        () => _Film(form, episode: firstEpisode, segments: [_intro]),
        (tester, film) async {
          Rect? chip() => film.placeOf(PlayerStop.skip.name);
          await film.hide(tester);
          await report(
            tester,
            film.engine,
            position: const Duration(seconds: 70),
          );
          await film.rest(tester);
          final alone = chip()!;
          final onTv = form == PlayerFormFactor.tv;
          expect(film.focus.at, onTv ? PlayerStop.skip : null);
          await playFor(tester, const Duration(seconds: 9));
          expect(chip(), isNotNull);
          await playFor(tester, const Duration(seconds: 1));
          await film.rest(tester);
          expect(film.osd.layers, isEmpty);
          expect(film.focus.at, isNull);

          film.showControls();
          await film.rest(tester);
          expect(chip()!.bottom, lessThan(alone.bottom));
          expect(film.focus.at, onTv ? PlayerStop.playPause : null);
          await film.hide(tester);
          film.showControls();
          await film.rest(tester);
          film.engine.calls.clear();
          await film.click(tester, PlayerStop.skip.name);
          expect(film.calls, contains('seek:120000'));
        },
      );
    }

    _test(
      'to skip stays under the pointer, and goes once that has left it',
      () => _Film(
        PlayerFormFactor.desktop,
        episode: firstEpisode,
        segments: [_intro],
      ),
      (tester, film) async {
        await film.hide(tester);
        await report(
          tester,
          film.engine,
          position: const Duration(seconds: 70),
        );
        await film.rest(tester);
        await film.moveTo(tester, film.placeOf(PlayerStop.skip.name)!.center);
        await playFor(tester, const Duration(seconds: 12));
        expect(film.placeOf(PlayerStop.skip.name), isNotNull);
        await film.hide(tester);
      },
    );

    _test(
      'the chip alone shows a mouse that moves on it, and hides one that rests',
      () => _Film(
        PlayerFormFactor.desktop,
        episode: firstEpisode,
        segments: [_intro],
      ),
      (tester, film) async {
        await film.hide(tester);
        expect(film.osd.calls.last, 'pointer:0');
        Future<void> at(int seconds) async {
          await report(
            tester,
            film.engine,
            position: Duration(seconds: seconds),
          );
          await film.rest(tester);
        }

        await at(70);
        expect(film.film.mode.value, ChromeMode.hidden);
        expect(film.osd.calls.last, 'pointer:3000');
        await at(130);
        expect(film.film.prompts.prompt, isNull);
        expect(film.osd.calls.last, 'pointer:0');
      },
    );

    _test(
      'of the next episode counts down, and takes a no',
      () {
        return _Film(PlayerFormFactor.desktop, episode: firstEpisode);
      },
      (tester, film) async {
        await film.hide(tester);
        await report(
          tester,
          film.engine,
          position: filmLength - const Duration(seconds: 10),
        );
        await film.rest(tester);
        expect(film.shows('The Hollow'), isTrue);
        final before = film.osd.layers[OsdLayer.prompts.index];
        await tester.pump(const Duration(milliseconds: 1100));
        expect(film.osd.layers[OsdLayer.prompts.index], isNot(before));
        await film.click(tester, PlayerStop.notNext.name);
        expect(film.session.viewState.value.upNext, isNull);
        expect(film.shows('The Hollow'), isFalse);
      },
    );

    _test(
      'of the next episode stands beside the controls, in Arabic too',
      () => _Film(
        PlayerFormFactor.desktop,
        episode: firstEpisode,
        titleBar: false,
        locale: const Locale('ar'),
      ),
      (tester, film) async {
        await report(
          tester,
          film.engine,
          position: filmLength - const Duration(seconds: 10),
        );
        await film.rest(tester);
        expect(film.film.mode.value, isNot(ChromeMode.hidden));
        expect(film.session.viewState.value.upNext, isNotNull);
        expect(film.placeOf(PlayerStop.playNext.name), isNotNull);
        await film.key(tester, 'TAB');
        await film.rest(tester);
        expect(film.placeOf(PlayerStop.playNext.name), isNotNull);
      },
    );

    _test(
      'about beginning again comes with the controls, and goes with them',
      () => _Film(
        PlayerFormFactor.desktop,
        episode: firstEpisode,
        leftAt: filmLength ~/ 2,
      ),
      (tester, film) async {
        final begin = PlayerStop.startOver.name;
        // In the row, after the clock.
        expect(
          film.placeOf(begin)!.left,
          greaterThan(film.placeOf(PlayerStop.clock.name)!.right),
        );
        expect(
          film.placeOf(begin)!.center.dy,
          film.placeOf(PlayerStop.clock.name)!.center.dy,
        );
        // They stay while it is read.
        await tester.pump(PlaceHint.stays);
        await film.hide(tester);
        expect(film.placeOf(begin), isNull);
        expect(film.osd.calls.last, 'pointer:0');

        // A mouse that rests on it keeps it there.
        await film.moveTo(tester, _picture);
        await film.moveTo(tester, film.placeOf(begin)!.center);
        await playFor(tester, const Duration(seconds: 10));
        await film.rest(tester);
        expect(film.placeOf(begin), isNotNull);

        await film.click(tester, begin);
        expect(film.seeks, ['0']);
        await film.rest(tester);
        expect(film.film.mode.value, ChromeMode.full);
        expect(film.placeOf(begin), isNull);
      },
    );

    group('about another device\'s place, in the place of that', () {
      const offer = 'Go on from 1:03:00';
      final place = PlayerStop.startOver.name;
      late Completer<List<SyncProgressItem>> told;

      _Film left() {
        told = Completer();
        return _Film(
          PlayerFormFactor.desktop,
          leftAt: filmLength ~/ 4,
          elsewhere: () => told.future,
        );
      }

      /// The other device was at 70 % of the film. It is offered no longer than
      /// a quarter of a second ago.
      Future<void> tell(WidgetTester tester, _Film film) async {
        expect(film.shows(_l10n.startOver), isTrue);
        told.complete([_elsewhere]);
        for (var i = 0; i < 20 && !film.shows(offer); i++) {
          await playFor(tester, const Duration(milliseconds: 250));
        }
        expect(film.shows(offer), isTrue);
      }

      _test('is not meant by a click that began before it', left, (
        tester,
        film,
      ) async {
        await film.moveTo(tester, film.placeOf(place)!.center);
        film.osd.down('MBTN_LEFT');
        await tell(tester, film);
        await tester.pump(PlayerInput.chipSettles);
        film.osd.up('MBTN_LEFT');
        await film.rest(tester);
        expect(film.seeks, isEmpty);
        expect(film.shows(offer), isTrue);

        // The next one means it.
        await film.click(tester, place);
        expect(film.seeks, ['${const Duration(minutes: 63).inMilliseconds}']);
        expect(film.shows(offer), isFalse);
      });

      _test('nor by one that begins as it comes', left, (tester, film) async {
        await film.moveTo(tester, film.placeOf(place)!.center);
        await tell(tester, film);
        film.osd.press('MBTN_LEFT');
        await tester.idle();
        film.osd.down('MBTN_LEFT');
        await tester.pump(PlayerInput.chipSettles);
        film.osd.up('MBTN_LEFT');
        await film.rest(tester);
        expect(film.seeks, isEmpty);
        expect(film.shows(offer), isTrue);

        for (var i = 0; i < 20; i++) {
          if (film.focus.at == PlayerStop.startOver) break;
          await film.key(tester, 'TAB');
        }
        expect(film.focus.at, PlayerStop.startOver);
        await film.key(tester, 'ENTER');
        expect(film.seeks, ['${const Duration(minutes: 63).inMilliseconds}']);
        await film.rest(tester);
        expect(film.shows(offer), isFalse);
      });

      _test('brings the controls with it, and stays under a mouse', left, (
        tester,
        film,
      ) async {
        // On its place, which a mouse that rests doesn't show.
        final at = film.placeOf(place)!.center;
        film.osd.leave();
        for (var i = 0; i < 20; i++) {
          if (film.film.mode.value == ChromeMode.hidden) break;
          await tester.pump(const Duration(milliseconds: 500));
        }
        await film.rest(tester);
        expect(film.shows(_l10n.startOver), isFalse);
        told.complete([_elsewhere]);
        for (var i = 0; i < 20 && !film.shows(offer); i++) {
          await playFor(tester, const Duration(milliseconds: 250));
        }
        expect(film.film.mode.value, ChromeMode.full);
        expect(film.shows(offer), isTrue);
        await film.moveTo(tester, at);
        await playFor(tester, PlaceHint.stays + const Duration(seconds: 2));
        expect(film.shows(offer), isTrue);

        await film.moveTo(tester, _picture);
        await playFor(tester, PlaceHint.stays);
        await film.rest(tester);
        expect(film.shows(offer), isFalse);
        expect(film.seeks, isEmpty);
      });
    });

    _test(
      'about beginning again has its lower edge, though it lies on the seek bar',
      () => _Film(
        PlayerFormFactor.desktop,
        episode: firstEpisode,
        leftAt: filmLength ~/ 2,
      ),
      (tester, film) async {
        film.osd.resize(const Size(330, 620));
        await film.rest(tester);
        final begin = film.placeOf(PlayerStop.startOver.name)!;
        final bar = film.placeOf(PlayerStop.seekBar.name)!;
        expect(begin.overlaps(bar), isTrue);
        await film.clickAt(tester, begin.bottomCenter - const Offset(0, 1));
        await film.rest(tester);
        expect(film.seeks, ['0']);
      },
    );

    _test(
      'about beginning again gives way where it has no room',
      () => _Film(
        PlayerFormFactor.desktop,
        episode: firstEpisode,
        leftAt: filmLength ~/ 2,
      ),
      (tester, film) async {
        final begin = PlayerStop.startOver.name;
        final bar = PlayerStop.seekBar.name;
        // Above the seek bar where the row has none, and over the next episode's
        // card if that stands there.
        film.osd.resize(const Size(330, 620));
        await film.rest(tester);
        final alone = film.placeOf(begin)!;
        expect(alone.center.dy, lessThan(film.placeOf(bar)!.top));
        await report(
          tester,
          film.engine,
          // This file ends soon after that place.
          position: filmLength ~/ 2 + const Duration(seconds: 10),
          duration: filmLength ~/ 2 + const Duration(seconds: 20),
        );
        await film.rest(tester);
        final card = film.placeOf(osdCard)!;
        expect(film.placeOf(begin)!.bottom, lessThanOrEqualTo(card.top));

        // Between that and the title there is none here.
        film.osd.resize(const Size(330, 300));
        await film.rest(tester);
        expect(film.placeOf(PlayerStop.playNext.name), isNotNull);
        expect(film.placeOf(begin), isNull);
        // It can't have the focus either.
        for (var i = 0; i < 12; i++) {
          await film.key(tester, 'TAB');
          expect(film.focus.at, isNot(PlayerStop.startOver));
        }
        film.osd.resize(_screen);
        await film.rest(tester);
        expect(film.placeOf(begin), isNotNull);
      },
    );

    _test(
      'goes while the thumb is dragged, and the lines keep clear of the card',
      () => _Film(PlayerFormFactor.desktop, episode: firstEpisode),
      (tester, film) async {
        await film.hide(tester);
        film.engine.calls.clear();
        // Narrow enough for a full line to meet the card.
        film.osd.resize(const Size(900, 600));
        await report(
          tester,
          film.engine,
          position: filmLength - const Duration(seconds: 10),
        );
        await film.rest(tester);
        final card = film.placeOf(osdCard)!;
        expect(film.asides.last, noLinesAside);
        expect(
          film.insets.last * 600,
          greaterThanOrEqualTo(600 - card.top - 40),
        );
        expect(film.insets.last, greaterThan(0));

        await film.moveTo(tester, _picture);
        await film.rest(tester);
        final bar = film.placeOf(PlayerStop.seekBar.name)!;
        await film.moveTo(tester, bar.center);
        film.osd
          ..down('MBTN_LEFT')
          ..move(bar.center.dx - 40, bar.center.dy);
        await film.rest(tester);
        expect(film.film.seekBar.value.scrub.on, isTrue);
        expect(film.placeOf(osdCard), isNull);
        expect(film.insets.last, closeTo(1 - bar.top / 600, 0.001));
        film.osd.up('MBTN_LEFT');
        await film.rest(tester);
      },
    );

    _test('has the engine\'s figures while they are wanted', _desktop, (
      tester,
      film,
    ) async {
      bool shows() => film.drawn.scenes.containsKey(OsdLayer.figures);
      film.engine
        ..statsNow = const PlaybackStats(route: 'mpv', droppedFrames: 3)
        ..statsAsked = 0;
      await tester.pump(const Duration(seconds: 3));
      expect(film.engine.statsAsked, 0, reason: 'nobody wants to know');
      expect(shows(), isFalse);

      film.film.wants = (pictures: true, figures: true);
      await film.rest(tester);
      expect(film.shows('mpv'), isTrue);
      // The app is behind the film's window, which it always is.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      film.engine.statsNow = const PlaybackStats(
        route: 'mpv',
        droppedFrames: 4,
      );
      await tester.pump(const Duration(seconds: 1));
      await film.rest(tester);
      expect(film.shows('4'), isTrue);

      // The key for them takes them away, and nothing is asked any more.
      await film.key(tester, 'i');
      await film.rest(tester);
      expect(shows(), isFalse);
      film.engine.statsAsked = 0;
      await tester.pump(const Duration(seconds: 3));
      expect(film.engine.statsAsked, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });
    _test('what passes by itself is told for a moment', _desktop, (
      tester,
      film,
    ) async {
      for (final kind in [NfToastKind.info, NfToastKind.error]) {
        final toast = NfToast('Said in passing', kind: kind);
        film.drawn.toast(toast);
        await film.rest(tester);
        await tester.pump(toast.effectiveDuration - const Duration(seconds: 1));
        expect(film.drawn.scenes[OsdLayer.toast], isNotNull);
        await tester.pump(const Duration(seconds: 1));
        expect(film.drawn.scenes[OsdLayer.toast], isNull);
      }
    });

    _test(
      'the chip that skips takes a click',
      () {
        return _Film(
          PlayerFormFactor.desktop,
          episode: firstEpisode,
          segments: [
            SkipSegment(startTime: 60, endTime: 120, type: SkipType.intro),
          ],
        );
      },
      (tester, film) async {
        await report(
          tester,
          film.engine,
          position: const Duration(seconds: 70),
        );
        await film.rest(tester);
        expect(film.film.prompts.prompt, isA<SkipPrompt>());
        expect(film.shows(_l10n.skipIntro), isTrue);
        await film.click(tester, PlayerStop.skip.name);
        expect(film.seeks.single, startsWith('120000'));
      },
    );

    // Both stand so close over the line that they lie on a part of where a click
    // is the seek bar's.
    _test(
      'a click that just misses the chip is its own, and lower the seek bar\'s',
      () => _Film(
        PlayerFormFactor.desktop,
        episode: firstEpisode,
        segments: [
          SkipSegment(startTime: 60, endTime: 120, type: SkipType.intro),
        ],
      ),
      (tester, film) async {
        Future<Rect> chip() async {
          await report(
            tester,
            film.engine,
            position: const Duration(seconds: 70),
          );
          await film.moveTo(tester, _picture);
          await film.rest(tester);
          return film.placeOf(PlayerStop.skip.name)!;
        }

        const metrics = PlayerMetrics(
          device: DeviceClass.desktop,
          window: _screen,
        );
        final its = await chip();
        final line = metrics.seekTrack.center.dy;
        expect(line - its.bottom, closeTo(metrics.askGap / 2, 1));
        await film.clickAt(tester, its.bottomCenter + const Offset(0, 1));
        await film.rest(tester);
        // Near the end of the film.
        expect(int.parse(film.seeks.single.split(':').first), greaterThan(1e6));

        await chip();
        await film.clickAt(tester, its.bottomCenter - const Offset(0, 1));
        await report(
          tester,
          film.engine,
          position: const Duration(seconds: 121),
        );
        expect(film.seeks.last, startsWith('120000'));
        // It has gone, and the seek bar lay behind it.
        await film.clickAgain(tester);
        await film.rest(tester);
        expect(film.placeOf(PlayerStop.skip.name), isNull);
        expect(film.seeks, hasLength(2));
      },
    );

    _test(
      'a click that just misses the card of the next episode does nothing',
      () => _Film(PlayerFormFactor.desktop, episode: firstEpisode),
      (tester, film) async {
        await report(
          tester,
          film.engine,
          position: filmLength - const Duration(seconds: 10),
        );
        await film.moveTo(tester, _picture);
        await film.rest(tester);
        const metrics = PlayerMetrics(
          device: DeviceClass.desktop,
          window: _screen,
        );
        final card = film.placeOf(osdCard)!;
        expect(
          metrics.seekTrack.center.dy - card.bottom,
          closeTo(metrics.askGap, 1),
        );
        film.engine.calls.clear();
        await film.clickAt(tester, card.bottomCenter + const Offset(0, 3));
        await film.rest(tester);
        expect(film.calls, isEmpty);
        expect(film.placeOf(osdCard), isNotNull);
        await film.clickAt(
          tester,
          card.bottomCenter + Offset(0, metrics.askGap / 2 + 1),
        );
        await film.rest(tester);
        expect(film.seeks, isNotEmpty);
      },
    );
  });

  group('subtitles', () {
    _test('of mpv keep clear of the bars, however large the window', _desktop, (
      tester,
      film,
    ) async {
      final bar = film.placeOf(PlayerStop.seekBar.name)!;
      await film.hide(tester);
      expect(film.insets, [0]);
      film.engine.calls.clear();
      await film.moveTo(tester, _picture);
      await film.rest(tester);
      expect(film.insets, [closeTo(1 - bar.top / _screen.height, 0.001)]);

      film.engine.calls.clear();
      film.osd.resize(_screen * 2);
      await film.rest(tester);
      expect(film.insets.single, lessThan(1 - bar.top / _screen.height));
      // No room for the bars, so none for them.
      film.osd.resize(const Size(200, 120));
      await film.rest(tester);
      expect(film.insets.last, 0);
    });

    _test(
      'whose last part never comes show the lines that are there',
      () => _Film(PlayerFormFactor.desktop, served: _halfASubtitle),
      (tester, film) async {
        final files = film.session.tracks.sideCars;
        final track = files.addViewerTrack(
          Uri.parse('https://site.test/index.m3u8'),
        );
        await files.select(track);
        await film.rest(tester);
        expect(files.isWhole(track), isFalse);
        expect(film.shows('Still here'), isTrue);

        // At its end it goes, by its own clock: nothing else tells of it.
        debugMonotonicMicros = 3000000;
        await tester.pump(const Duration(seconds: 3));
        expect(film.shows('Still here'), isFalse);
        expect(film.drawn.scenes[OsdLayer.lines], isNull);
        await files.select(null);
      },
    );
  });
}
