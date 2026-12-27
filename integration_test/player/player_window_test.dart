/// The player in a window of the engine's own (plan NP-08, Task 27), in the real
/// app on Windows and Linux: a film is opened, every control is used by key and
/// by mouse as libmpv hears them, and a picture of each is kept to be looked at
/// beside the boards.
///
/// ```
/// flutter drive -d linux --driver test_driver/integration_test.dart \
///   --target integration_test/player/player_window_test.dart \
///   --dart-define=SKYSTREAM_CHANNEL=preview --dart-define=QOE_E2E=true \
///   --dart-define=QOE_HOST=10.0.2.2 [--dart-define=QOE_PORT=18081]
/// ```
///
/// Not with `flutter test`: that makes a binding before this file can make the
/// app's own.
///
/// In a VM it is the step `player-window` of its round. It prints `WINDOW {json}`
/// for each step, and `SHOT name n/of base64` for each picture:
/// `tool/qoe/vm/shots.py LOG FOLDER` puts those together again.
// The printed lines are the report.
// ignore_for_file: avoid_print
// The player's own provider is given by its page.
// ignore_for_file: riverpod_lint/provider_dependencies
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart'
    show Center, MaterialPageRoute, Navigator, Scaffold, Text;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_player_mpv/osd.dart' show OsdScene, OsdText, OsdTextField;
import 'package:sky_player_mpv/sky_player_mpv.dart'
    show MpvException, MpvHostInfo;
import 'package:sky_player_mpv/testing.dart' show MpvWithLog, ScreenSizes;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show EngineWindow, TrackInfo, TrackRef, TrackType;
import 'package:skystream/app/desktop/app_binding.dart'
    show AppBehindFilmBinding;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/presentation/osd/osd_host.dart'
    show OsdLayer;
import 'package:skystream/features/player/presentation/osd/osd_motion.dart';
import 'package:skystream/features/player/presentation/osd/osd_player_view.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart'
    show PlayerScreenTestHooks, PlayerScreen;
import 'package:window_manager/window_manager.dart';

import '../../test/features/player/support/osd_scene_painter.dart' show partsOf;
import '../cloudstream/support.dart';
import '../support/film_window.dart' show middleOf;

const _run = bool.fromEnvironment('QOE_E2E');
const _host = String.fromEnvironment('QOE_HOST', defaultValue: '127.0.0.1');
const _port = int.fromEnvironment('QOE_PORT', defaultValue: 18081);

/// The app's own, or its hidden window would be an app out of sight: Flutter
/// asks for no frame then, and nothing that waits for one would ever come.
class _Binding extends IntegrationTestWidgetsFlutterBinding
    with AppBehindFilmBinding {}

/// The mpv that plays now.
late MpvWithLog _mpv;

String _url(String path) => 'http://$_host:$_port/$path';

void main() {
  _Binding().framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  MpvWithLog.keep(onStart: (mpv) => _mpv = mpv);

  testWidgets(
    "every control, in mpv's window",
    skip: !_run,
    timeout: const Timeout(Duration(minutes: 10)),
    (tester) async {
      await withApp(tester, (container) async {
        // Off unless a viewer wants them, and one of the pictures is of them.
        final preferences = container.read(preferencesProvider);
        await preferences.set(PrefKeys.playerStatsOverlay, true);
        final round = _Round(tester);
        try {
          await round.opens();
          for (final step in [
            round.usesTheBars,
            round.usesThePanel,
            round.showsSubtitles,
            round.usesTheMouse,
            round.asksInTheApp,
            round.goesToTheNext,
            round.changesTracks,
            round.measuresPictures,
          ]) {
            // Every question would take its whole limit, and the test's end
            // would come before the player is left.
            if (round.isSilent) break;
            await step();
          }
        } finally {
          await round.leaves();
          await preferences.set(PrefKeys.playerStatsOverlay, false);
        }
        expect(round.wrong, isEmpty);
      });
    },
  );
}

/// One film, or two of a series, from the app's window into mpv's and back.
final class _Round {
  _Round(this._tester);

  final WidgetTester _tester;
  final _clock = Stopwatch()..start();

  /// What wasn't as it should be. The round goes on all the same: each picture is
  /// worth something by itself.
  final wrong = <String>[];

  void _say(String step, [Map<String, Object?> what = const {}]) => print(
    'WINDOW ${jsonEncode({'step': step, 'at': _clock.elapsedMilliseconds, ...what})}',
  );

  void _check(String what, bool isRight) {
    if (!isRight) wrong.add(what);
    _say(isRight ? 'ok' : 'WRONG', {'what': what});
  }

  PlayerScreenTestHooks get _screen =>
      _tester.state(find.byType(PlayerScreen, skipOffstage: false))
          as PlayerScreenTestHooks;

  PlaybackNotifier get _playback => _screen.debugPlayback;

  OsdPlayerViewState get _drawn =>
      _tester.state(find.byType(OsdPlayerView, skipOffstage: false));

  Map<OsdLayer, OsdScene> get _scenes => _drawn.scenes;

  /// The app's window is hidden meanwhile, and on Linux no frame of it comes: so
  /// time goes by without waiting for one.
  Future<void> _wait([int ms = 250]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  /// mpv has stopped answering, or is gone. Nothing is asked of it any more.
  bool isSilent = false;

  /// Whether [isSo] within [seconds].
  Future<bool> _until(bool Function() isSo, {int seconds = 10}) async {
    final end = _clock.elapsed + Duration(seconds: seconds);
    while (!isSo()) {
      if (isSilent || _clock.elapsed > end) return false;
      await _wait(50);
    }
    return true;
  }

  /// How big the screen is to Flutter, to the engine before it has heard anything
  /// of mpv, and to mpv itself. Automatic quality goes by that. At a broken scale
  /// on Wayland the engine has to guess, and too much would be a needless load.
  /// Its guesses are for screens of 16:9 and 16:10. One of 4:3, as a VM can have,
  /// it takes for the next larger one.
  Future<void> _screens() async {
    final host = MpvHostInfo.current();
    final guesses = ScreenSizes(host).all;
    final width = await _ask(['expand-text', r'${=display-width}']);
    final height = await _ask(['expand-text', r'${=display-height}']);
    _say('screens', {
      'flutter': [for (final it in host.screens()) '${it.size} x${it.scale}'],
      'engine': ['$guesses'],
      'mpv': '$width x $height',
    });
    final lines = int.tryParse('$height') ?? 0;
    final isWide = (int.tryParse('$width') ?? 0) >= lines * 1.59;
    _check(
      "the engine doesn't take the screen for a larger one",
      !isWide || guesses.length != 1 || guesses.single.height <= lines * 1.02,
    );
  }

  /// Both windows in logical pixels. A title bar or a border that only one of them
  /// has is a few of them.
  Future<void> _standsLikeTheApp(ui.Size apps) async {
    final osd = _playback.engine.osd!;
    ui.Size mpvs() => osd.size.value / osd.scale.value;
    _check(
      "mpv's window is as large as the app's",
      await _until(
        () =>
            (mpvs().width - apps.width).abs() < 48 &&
            (mpvs().height - apps.height).abs() < 48,
        seconds: 5,
      ),
    );
    _say('sizes', {'app': '$apps', 'mpv': '${mpvs()}'});
  }

  /// What mpv answers, or null if it refuses, which is said and ends nothing.
  Future<Object?> _ask(List<Object?> command) =>
      _unless(command.take(2).join(' '), () => _mpv.command(command));

  Future<Object?> _unless(String what, Future<Object?> Function() ask) async {
    if (isSilent) return null;
    try {
      return await ask().timeout(const Duration(seconds: 15));
    } on MpvException catch (error) {
      _say('refused', {'what': '$what: $error'});
    } on TimeoutException {
      isSilent = true;
      _check('mpv answers $what', false);
    } on StateError {
      isSilent = true;
      _check('mpv is still there for $what', false);
    }
    return null;
  }

  Future<void> _plays() async {
    if (_playback.value.isPlaying) return;
    await _unless('play', () async {
      await _playback.play();
      return null;
    });
  }

  Future<void> _key(String names) async {
    for (final name in names.split(' ')) {
      await _ask(['keypress', name]);
      await _wait(120);
    }
  }

  /// Whether [layer] comes up. Escape is only for what is open: with nothing
  /// open it leaves the player.
  Future<bool> _opens(OsdLayer layer) async {
    final isOpen = await _until(() => _scenes[layer] != null, seconds: 3);
    if (!isOpen) _check('${layer.name} opens', false);
    return isOpen;
  }

  Future<void> _closes(OsdLayer layer) async {
    await _key('ESC');
    if (!await _until(() => _scenes[layer] == null, seconds: 3)) {
      _check('ESC closes ${layer.name}', false);
    }
  }

  /// Whether the film goes on: its place moves, and doesn't only seem to.
  Future<bool> _goesOn({int seconds = 10}) async {
    await _plays();
    final from = _playback.value.position;
    return _until(() {
      final value = _playback.value;
      final on = value.position - from;
      return value.isPlaying &&
          on > const Duration(milliseconds: 700) &&
          on < Duration(seconds: seconds + 5);
    }, seconds: seconds);
  }

  /// The film's window covers the app's first, which goes behind it. The first
  /// time that takes longest.
  Future<void> _appHides({required int from}) async {
    var isHidden = false;
    for (var n = 0; n < 200 && !isHidden; n++) {
      isHidden = !await windowManager.isVisible();
      if (!isHidden) await _wait(50);
    }
    _check("the app's window is hidden", isHidden);
    _say('hidden', {'ms': _clock.elapsedMilliseconds - from});
  }

  /// Whether the picture itself goes on: the clock and the sound do so without
  /// it, too. Three that differ, since one may still come when it stands.
  Future<bool> _pictureGoesOn({int seconds = 5}) async {
    Future<Uint8List?> take() async {
      final raw = await _ask(['screenshot-raw', 'video', 'bgr0']) as Map?;
      return raw?['data'] as Uint8List?;
    }

    await _plays();
    final end = _clock.elapsed + Duration(seconds: seconds);
    var last = await take();
    for (var different = 0; different < 2;) {
      if (isSilent || _clock.elapsed > end) return false;
      await _wait(200);
      final next = await take();
      if (next == null || listEquals(next, last)) continue;
      last = next;
      different++;
    }
    return true;
  }

  /// What mpv says of [property], or null.
  Future<String?> _tell(String property) async =>
      (await _unless(property, () => _mpv.getProperty(property)))?.toString();

  /// Whether mpv says of [property] what [isSo] wants, within [seconds].
  Future<bool> _untilMpv(
    String property,
    bool Function(String value) isSo, {
    int seconds = 10,
  }) async {
    final end = _clock.elapsed + Duration(seconds: seconds);
    while (!isSo(await _tell(property) ?? '')) {
      if (isSilent || _clock.elapsed > end) return false;
      await _wait(50);
    }
    return true;
  }

  /// Whether picture and sound are at the same place of the film.
  Future<bool> _areTogether() => _untilMpv('avsync', (apart) {
    final seconds = double.tryParse(apart);
    return seconds != null && seconds.abs() < 0.5;
  }, seconds: 3);

  /// The controls go by themselves while the film plays.
  Future<bool> _barsGo() async {
    await _plays();
    return _until(() => _scenes[OsdLayer.buttons] == null, seconds: 12);
  }

  /// The middle of the part [id], or null if that doesn't show: a strip or a
  /// list may cut it off.
  ui.Offset? _placeOf(String id) => middleOf(_scenes.values, id);

  bool _shows(String text) => _scenes.values
      .expand(partsOf)
      .any((it) => it.$1 is OsdText && (it.$1 as OsdText).text.contains(text));

  /// Where the line is that says [text], or null. The start of it, for a click.
  ui.Offset? _placeOfText(String text) {
    for (final (part, by) in _scenes.values.expand(partsOf)) {
      if (part case OsdText(text: final its, :final at, :final size)
          when its.contains(text)) {
        return at + by + ui.Offset(size / 2, size / 2);
      }
    }
    return null;
  }

  Future<void> _point(ui.Offset at) async {
    await _ask(['mouse', at.dx.round(), at.dy.round()]);
    await _wait(150);
  }

  Future<bool> _click(String id) => _clickAt(_placeOf(id), id);

  Future<bool> _clickAt(ui.Offset? at, String what) async {
    if (at == null) {
      _check('$what is there to be clicked', false);
      return false;
    }
    await _point(at);
    await _ask(['keypress', 'MBTN_LEFT']);
    // Longer than the time in which a second click makes two of them.
    await _wait(500);
    return true;
  }

  /// A picture of all that mpv's window shows.
  Future<void> _shot(String name) async {
    try {
      final came = await _keep(name).timeout(const Duration(seconds: 20));
      if (!came) _check('the picture $name', false);
    } on TimeoutException {
      _check('the picture $name in time', false);
    }
  }

  Future<bool> _keep(String name) async {
    final raw = await _ask(['screenshot-raw', 'window', 'bgr0']) as Map?;
    if (raw == null) return false;
    final (width, height) = (raw['w']! as int, raw['h']! as int);
    final stride = raw['stride']! as int;
    final data = raw['data']! as Uint8List;
    final done = Completer<ui.Image>();
    // The fourth byte is no alpha there.
    for (var i = 3; i < data.length; i += 4) {
      data[i] = 255;
    }
    ui.decodeImageFromPixels(
      data,
      width,
      height,
      ui.PixelFormat.bgra8888,
      done.complete,
      rowBytes: stride,
    );
    final image = await done.future;
    final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    image.dispose();
    final text = base64Encode(png.buffer.asUint8List());
    // A line of a log has a limit on Windows.
    const most = 4000;
    final of = (text.length / most).ceil();
    for (var n = 0; n < of; n++) {
      final to = (n + 1) * most;
      print(
        'SHOT $name ${n + 1}/$of '
        '${text.substring(n * most, to > text.length ? text.length : to)}',
      );
    }
    _say('shot', {'name': name, 'width': width, 'height': height});
    return true;
  }

  // The steps.

  static MultimediaItem get _series => MultimediaItem(
    title: 'Harbour Lights',
    url: _url('prog.mp4'),
    posterUrl: '',
    // Whose links are the addresses themselves.
    provider: 'Remote',
    contentType: MultimediaContentType.series,
    episodes: [
      for (final (number, name, path) in const [
        (1, 'The long way home', 'prog.mp4'),
        (2, 'The hollow', 'hls/master.m3u8'),
        (3, 'Low water', 'dash/manifest.mpd'),
      ])
        Episode(name: name, url: _url(path), season: 1, episode: number),
    ],
  );

  /// A subtitle that mpv draws, and one with a part that never comes, which the
  /// app draws.
  static const _whole = 'Harbour whole';
  static const _inParts = 'Harbour in parts';

  Future<void> opens() async {
    final series = _series;
    final episode = series.episodes!.first;
    // A viewer picks a film in the app's window. Before that is up, a film has no
    // place to take over, and mpv's window comes in the size of the film.
    var isAppUp = false;
    for (var n = 0; n < 600 && !isAppUp; n++) {
      isAppUp = await windowManager.isVisible();
      if (!isAppUp) await _wait(50);
    }
    _check("the app's window is up before the film", isAppUp);
    await _wait(500);
    final apps = _tester.view.physicalSize / _tester.view.devicePixelRatio;
    final from = _clock.elapsedMilliseconds;
    unawaited(
      ProviderScope.containerOf(
            _tester.element(find.byType(Scaffold).first),
            listen: false,
          )
          .read(appNavigatorProvider)
          .openPlayer(
            PlayerLaunch(
              item: series,
              videoUrl: episode.url,
              episode: episode,
              preloadedStreams: [
                StreamResult(
                  url: episode.url,
                  source: 'Harbour 1080p',
                  subtitles: [
                    SubtitleFile(url: _url('subs_eng.srt'), label: _whole),
                    SubtitleFile(
                      url: _url('hls/sub_spa/index.m3u8'),
                      label: _inParts,
                    ),
                  ],
                ),
                StreamResult(
                  url: _url('prog.mkv'),
                  source: 'Harbour 1080p MKV',
                ),
              ],
            ),
          ),
    );
    await waitFor(
      _tester,
      find.byType(PlayerScreen, skipOffstage: false),
      timeout: const Duration(minutes: 1),
    );
    final isUp = await _until(
      () => _playback.engine.window!.isVisible,
      seconds: 60,
    );
    _check("mpv's window comes up", isUp);
    _say('picture', {'ms': _clock.elapsedMilliseconds - from});
    if (!isUp) fail('There is no film: $wrong');
    await _appHides(from: from);
    final state = _tester.binding.lifecycleState;
    _check(
      'the app counts as in front behind the film',
      state != ui.AppLifecycleState.hidden,
    );
    _say('state', {'app': state?.name});
    _check('the film plays', await _goesOn());
    await _screens();
    await _standsLikeTheApp(apps);
    // The pictures are of what is there, and not of what is on its way.
    _drawn.mayMove = false;
    await _shot('01-opened');
  }

  Future<void> usesTheBars() async {
    await _key('SPACE');
    _check('SPACE pauses', await _until(() => !_playback.value.isPlaying));
    await _wait(600);
    final before = _playback.value.position;
    await _shot('02-paused');
    _check('and the film stands', _playback.value.position == before);
    await _key('RIGHT RIGHT RIGHT');
    await _shot('03-seeking');
    _check(
      'three times RIGHT goes ahead',
      await _until(
        () => _playback.value.position - before > const Duration(seconds: 20),
      ),
    );
    final volume = _playback.value.volume;
    await _key('UP UP');
    _say('volume', {'before': volume, 'after': _playback.value.volume});
    _check(
      'twice UP is louder',
      await _until(() => _playback.value.volume > volume, seconds: 3),
    );
    await _shot('04-volume');
    await _wait(1200);
    // They are wanted from the start, and the key takes them away.
    await _opens(OsdLayer.figures);
    await _shot('05-figures');
    await _key('i');
    _check(
      'i takes the figures away',
      await _until(() => _scenes[OsdLayer.figures] == null, seconds: 3),
    );
    await _key(']');
    _check(
      '] is faster',
      await _until(() => _playback.value.rate > 1, seconds: 3),
    );
    await _shot('06-speed-said');
    await _key('[');
    _check(
      '[ is as fast as before',
      await _until(() => _playback.value.rate == 1, seconds: 3),
    );
    await _key('TAB TAB');
    _say('focus', {'at': _drawn.focused?.name});
    _check('TAB brings the focus', _drawn.focused != null);
    await _shot('07-focus');
    _check('the controls go by themselves', await _barsGo());
    await _shot('08-alone');
  }

  Future<void> usesThePanel() async {
    await _key('o');
    _check(
      'o opens the panel',
      await _until(() => _scenes[OsdLayer.panel] != null),
    );
    // What each of them shows and no other does. Only the quality needn't be
    // there: this film has one.
    final tabs = <String, bool Function()>{
      'sources': () => _shows('Harbour 1080p MKV'),
      'quality': () => true,
      'audio': () => _placeOf('panel.row.delay') != null,
      'subtitles': () => _placeOf('panel.row.load') != null,
      'episodes': () => _shows('The hollow'),
    };
    for (final MapEntry(key: tab, value: isOpen) in tabs.entries) {
      if (tab == 'quality' && _placeOf('panel.tab.$tab') == null) {
        _say('no tab', {'name': tab});
        continue;
      }
      if (!await _click('panel.tab.$tab')) continue;
      _check('the tab $tab opens', await _until(isOpen, seconds: 5));
      // mpv draws it with the next picture.
      await _wait(300);
      await _shot('10-panel-$tab');
    }
    await _click('panel.tab.subtitles');
    // The delay is set in its row. One subtitle has no second beside it.
    for (final page in const ['style', 'search', 'second']) {
      if (page == 'second' && _placeOf('panel.row.$page') == null) {
        _say('no row', {'name': page});
        continue;
      }
      if (!await _click('panel.row.$page')) continue;
      final isOpen = await _until(
        () => _placeOf('panel.back') != null,
        seconds: 5,
      );
      _check('the page $page opens', isOpen);
      if (!isOpen) continue;
      await _shot('11-page-$page');
      if (page == 'search') {
        // Letters of two scripts, as a keyboard sends them.
        await _click('panel.field');
        await _key('a b ಕ न ि');
        final field = _scenes.values
            .expand(partsOf)
            .map((it) => it.$1)
            .whereType<OsdTextField>()
            .firstOrNull;
        _say('typed', {'text': field?.text});
        _check('letters arrive', field?.text.endsWith('abಕनि') ?? false);
        await _shot('11-page-search-typed');
      }
      await _click('panel.back');
    }
    await _click('panel.close');
    _check(
      '× closes the panel',
      await _until(() => _scenes[OsdLayer.panel] == null),
    );
  }

  /// One in one file and one in parts, each alone and with the bars up: mpv draws
  /// them, and the bars lift them.
  Future<void> showsSubtitles() async {
    Future<void> picks(String row) async {
      await _key('o');
      if (!await _opens(OsdLayer.panel)) return;
      await _click('panel.tab.subtitles');
      row == 'off'
          ? await _click('panel.row.off')
          : await _clickAt(_placeOfText(row), row);
      await _click('panel.close');
      // It is on the window's own button now, and the bars stay for that.
      final ui.Size(:width, :height) = _playback.engine.osd!.size.value;
      await _point(ui.Offset(width / 2, height / 2));
    }

    // One part of it is never there. The app does without it.
    final client = HttpClient();
    Future<void> serve(String how) async {
      final request = await client.getUrl(Uri.parse(_url('_control/$how')));
      await (await request.close()).drain<void>();
    }

    await serve('host?errrate=1&errstatus=404&errpaths=sub_spa/seg09');
    try {
      await picks(_whole);
      _check('the bars go over a subtitle', await _barsGo());
      _check(
        'mpv shows the subtitle',
        await _untilMpv('sub-text', (text) => text.contains('ENG cue')),
      );
      _check('and nobody else', _scenes[OsdLayer.lines] == null);
      final low = double.tryParse(await _tell('sub-pos') ?? '') ?? 0;
      await _shot('15-subtitle-of-mpv');
      await _key('SPACE');
      await _opens(OsdLayer.buttons);
      await _wait(300);
      final lifted = double.tryParse(await _tell('sub-pos') ?? '') ?? 0;
      _say('lift', {'alone': low, 'with the bars': lifted});
      _check("the bars lift mpv's subtitle", low == 100 && lifted < 95);
      await _shot('16-subtitle-of-mpv-over-the-bars');
      await _plays();

      await picks(_inParts);
      _check('the bars go again', await _barsGo());
      // The app reads the parts and hands mpv what it has, since it can't draw
      // over the film. Three seconds of a line and one without: each picture has
      // to fall into a line, so it waits for a new one.
      Future<bool> aNewLine() async =>
          await _untilMpv('sub-text', (text) => text.isEmpty) &&
          await _untilMpv('sub-text', (text) => text.contains('SPA cue'));
      _check('mpv shows the subtitle in parts', await aNewLine());
      _check('and nobody else there', _scenes[OsdLayer.lines] == null);
      final alone = double.tryParse(await _tell('sub-pos') ?? '') ?? 0;
      await _shot('17-subtitle-in-parts');
      await aNewLine();
      await _key('SPACE');
      await _opens(OsdLayer.buttons);
      await _wait(300);
      final above = double.tryParse(await _tell('sub-pos') ?? '') ?? 0;
      _say('lift', {
        'alone': alone,
        'with the bars': above,
        'text': await _tell('sub-text'),
      });
      _check('the bars lift it, too', alone == 100 && above < 95);
      await _shot('18-subtitle-in-parts-over-the-bars');
      await _plays();
      await picks('off');
      _check(
        'no subtitle is left',
        await _until(() => _scenes[OsdLayer.lines] == null, seconds: 3) &&
            await _untilMpv('sid', (id) => id == 'false', seconds: 3),
      );
    } finally {
      await serve('reset');
      client.close(force: true);
    }
  }

  Future<void> usesTheMouse() async {
    final size = _playback.engine.osd!.size.value;
    await _point(ui.Offset(size.width / 2, size.height / 2));
    _check(
      'a mouse that moves brings the controls',
      await _until(
        () => _placeOf('playPause') != null && _placeOf('seekBar') != null,
        seconds: 3,
      ),
    );
    await _shot('20-mouse');
    // On a slow machine they are gone by then.
    await _point(ui.Offset(size.width / 2, size.height / 2 + 3));
    await _until(() => _placeOf('speed') != null, seconds: 3);
    if (_placeOf('speed') case final speed?) {
      await _point(speed);
      await _wait(900);
      await _shot('21-name-of-a-button');
      await _click('speed');
      if (await _opens(OsdLayer.dial)) {
        await _shot('22-dial-speed');
        await _closes(OsdLayer.dial);
      }
    } else {
      _check('the speed has a button', false);
    }
    await _point(ui.Offset(size.width / 2, size.height / 2 + 5));
    await _wait(300);
    if (_placeOf('volume') != null) {
      await _click('volume');
      if (await _opens(OsdLayer.dial)) {
        await _shot('23-dial-volume');
        await _closes(OsdLayer.dial);
      }
    } else {
      _check('the volume has a button', false);
    }
    if (_placeOf('seekBar') case final bar?) {
      await _point(bar);
      await _wait(600);
      await _shot('24-over-the-seek-bar');
    } else {
      _check('there is a seek bar', false);
    }
    final window = _playback.engine.window!;
    final wasFull = window.isFullscreen;
    await _key('f');
    _check(
      'f changes the window',
      await _until(() => window.isFullscreen != wasFull, seconds: 5),
    );
    await _wait(1000);
    await _point(ui.Offset(size.width / 2, size.height / 2 + 9));
    await _shot('25-other-window-size');
    await _key('f');
    _check(
      'and back',
      await _until(() => window.isFullscreen == wasFull, seconds: 5),
    );
    await _wait(1000);
  }

  /// Something of the app's comes over the player's page, as an extension's
  /// dialog does: with nothing open in mpv's window, and with the panel open. The
  /// app's window is hidden then, and may get no frame that would tell of it.
  Future<void> asksInTheApp() async {
    final mpvs = _playback.engine.window!;
    for (final withPanel in const [false, true]) {
      final what = withPanel ? 'over the open panel' : 'over the film';
      await _plays();
      if (withPanel) {
        await _key('o');
        await _opens(OsdLayer.panel);
      }
      final navigator = Navigator.of(
        _tester.element(find.byType(PlayerScreen, skipOffstage: false)),
      );
      final from = _clock.elapsedMilliseconds;
      final place = _playback.value.position;
      unawaited(
        navigator.push(
          MaterialPageRoute<void>(
            builder: (_) =>
                const Scaffold(body: Center(child: Text('A question'))),
          ),
        ),
      );
      var isApps = false;
      // mpv's window can take seconds to go after the app's is there.
      for (var n = 0; n < 300 && !isApps; n++) {
        await _wait(50);
        isApps = await windowManager.isVisible() && !mpvs.isVisible;
      }
      _check("a question $what brings the app's window", isApps);
      _say('question', {'ms': _clock.elapsedMilliseconds - from});
      await _wait(1000);
      navigator.pop();
      _check(
        "mpv's window is back after the question $what",
        await _until(() => mpvs.isVisible, seconds: 30),
      );
      const near = Duration(seconds: 5);
      _check(
        'the film goes on from its place',
        await _until(() {
          final value = _playback.value;
          return value.isPlaying &&
              value.position > place - near &&
              value.position < place + near * 4;
        }),
      );
      _check('and does go on', await _goesOn());
      if (withPanel) {
        _check('the panel is still open', _scenes[OsdLayer.panel] != null);
      }
      await _appHides(from: _clock.elapsedMilliseconds);
      if (_scenes[OsdLayer.panel] != null) await _closes(OsdLayer.panel);
    }
  }

  Future<void> goesToTheNext() async {
    await _plays();
    final hides = <int>[];
    final looks = Timer.periodic(const Duration(milliseconds: 20), (_) {
      if (!_playback.engine.window!.isVisible) {
        hides.add(_clock.elapsedMilliseconds);
      }
    });
    // The next one begins where an earlier round left it, if there was one.
    final before = _playback.value.position;
    final from = _clock.elapsedMilliseconds;
    try {
      await _key('n');
      await _wait(60);
      await _shot('30-between');
      final isThere = await _until(
        () =>
            _screen.debugSession.viewState.value.episode?.episode == 2 &&
            _playback.value.position > Duration.zero &&
            (_playback.value.position - before).abs() >
                const Duration(seconds: 10) &&
            _playback.value.isPlaying,
        seconds: 40,
      );
      _check('n plays the next episode', isThere);
      _say('next', {'ms': _clock.elapsedMilliseconds - from});
    } finally {
      looks.cancel();
    }
    _check("mpv's window stays up between the two", hides.isEmpty);
    await _wait(1500);
    _check('the next episode goes on', await _goesOn());
    _check('and so does its picture', await _pictureGoesOn());
    await _shot('31-next');
  }

  /// This episode is HLS with three qualities, two sounds and subtitles of its
  /// own. What is picked has to come at once, not where the loaded part ends. The
  /// subtitle stays on, for what Auto does by itself later.
  Future<void> changesTracks() async {
    final engine = _playback.engine;
    Iterable<TrackInfo> of(TrackType type) =>
        engine.tracks.where((it) => it.ref.type == type);
    TrackInfo? another(TrackType type) =>
        of(type).where((it) => !it.selected).firstOrNull;
    int ahead() =>
        engine.current.buffered.inSeconds - engine.current.clock.now.inSeconds;
    await _until(() => of(TrackType.video).length > 1);

    Future<void> picks(
      TrackType type,
      String what,
      Future<bool> Function() isThere,
    ) async {
      final track = another(type);
      if (track == null) return _check('there is $what', false);
      // With little loaded it would come at once by itself, and prove nothing.
      if (type != TrackType.text) {
        _check(
          'much is loaded before $what',
          await _until(() => ahead() > 10, seconds: 20),
        );
      }
      final loaded = ahead();
      final from = _clock.elapsedMilliseconds;
      await _unless('select $what', () async {
        // The last episode ended without a subtitle, as picked, and the app keeps
        // the next one without until the viewer picks one: by the app, as they do.
        await (type == TrackType.text
            ? _screen.debugSession.trackActions.selectSubtitle(track)
            : engine.selectTrack(track.ref));
        return null;
      });
      _check('$what comes at once', await isThere());
      _say('picked', {
        'what': '$what: ${track.label}',
        'ms': _clock.elapsedMilliseconds - from,
        'ahead': loaded,
      });
    }

    await picks(
      TrackType.text,
      "the stream's own subtitle",
      () => _untilMpv('sub-text', (text) => text.contains('cue')),
    );
    // Its lines have to meet a seam of the stream's parts.
    await _wait(4000);
    await picks(
      TrackType.video,
      'another quality',
      () => _pictureGoesOn(seconds: 2),
    );
    _check('its picture is that of the sound', await _areTogether());
    await picks(
      TrackType.audio,
      'another sound',
      () => _untilMpv(
        'audio-pts',
        (time) => double.tryParse(time) != null,
        seconds: 2,
      ),
    );
    _check('and the other sound is that of the picture', await _areTogether());
    await changesAgain(another, ahead);
    _check(
      'the subtitle is still there',
      await _untilMpv('sub-text', (text) => text.contains('cue')),
    );
    await _shot('32-another-quality');
    await _unless('leave the quality', () async {
      await engine.selectTrack(const TrackRef.auto(TrackType.video));
      return null;
    });
    _check('the picture goes on with Auto', await _pictureGoesOn());
  }

  /// Now and then mpv won't read the stream again for a track ("can't issue
  /// refresh seek"), and it would begin only where the loaded part ends. The
  /// engine sends it back then, so each change comes soon all the same.
  Future<void> changesAgain(
    TrackInfo? Function(TrackType type) another,
    int Function() ahead,
  ) async {
    final waits = <String>[];
    final told = _mpv.lines.length;
    for (var i = 0; i < 12; i++) {
      final type = i.isEven ? TrackType.video : TrackType.audio;
      final isLoaded = await _until(() => ahead() > 10, seconds: 20);
      final from = _clock.elapsedMilliseconds;
      await _playback.engine.selectTrack(another(type)!.ref);
      final isThere = type == TrackType.video
          ? await _pictureGoesOn()
          : await _untilMpv(
              'audio-pts',
              (time) => double.tryParse(time) != null,
            );
      final areTogether = await _areTogether();
      final passed = _clock.elapsedMilliseconds - from;
      final isRight = isLoaded && isThere && areTogether && passed < 5000;
      waits.add('${type.name} $passed${isRight ? '' : ' WRONG'}');
    }
    _say('again', {
      'ms': waits,
      'refused': _mpv.lines
          .skip(told)
          .where((line) => line.contains("can't issue refresh"))
          .length,
    });
    _check(
      'twelve changes behind each other come soon',
      waits.length == 12 && !waits.any((it) => it.endsWith('WRONG')),
    );
  }

  /// What the fade of the bars and the slide of the panel cost the film: pictures
  /// that come late or not at all, against the same without either.
  Future<void> measuresPictures() async {
    // mpv counts the late ones only where it goes by the screen's clock.
    final bySync = await _unless(
      'display-sync-active',
      () => _mpv.getProperty('display-sync-active'),
    );
    Future<double> read(String name) async =>
        double.tryParse(
          '${await _unless(name, () => _mpv.getProperty(name))}',
        ) ??
        double.nan;
    Future<void> measures(String what, Future<void> Function() work) async {
      final late = await read('vo-delayed-frame-count');
      final lost = await read('frame-drop-count');
      final from = _playback.value.position;
      final since = _clock.elapsedMilliseconds;
      await work();
      final went = (_playback.value.position - from).inMilliseconds;
      final passed = _clock.elapsedMilliseconds - since;
      final came = {
        'late': await read('vo-delayed-frame-count') - late,
        'lost': await read('frame-drop-count') - lost,
      };
      _check('mpv has figures for: $what', !came.values.any((n) => n.isNaN));
      _say(what, {
        for (final MapEntry(:key, :value) in came.entries)
          key: value.isNaN ? null : value,
        'sync': '$bySync',
        'went': went,
        'passed': passed,
      });
      // One that stands has no late picture.
      _check('the film went on: $what', went > passed * 0.8);
      _check('and its picture: $what', await _pictureGoesOn());
    }

    Future<void> theyGo() async => _check('the bars go', await _barsGo());
    Future<void> opensAndCloses(int times) async {
      for (var i = 0; i < times; i++) {
        await _key('o');
        if (!await _opens(OsdLayer.panel)) return;
        await _wait(300);
        await _closes(OsdLayer.panel);
        await _wait(200);
      }
    }

    final size = _playback.engine.osd!.size.value;
    // mpv counts from zero again behind another quality, and Auto may take one.
    final playing = _playback.engine.tracks
        .where((it) => it.ref.type == TrackType.video && it.selected)
        .firstOrNull;
    if (playing != null) {
      await _unless('keep the quality', () async {
        await _playback.engine.selectTrack(playing.ref);
        return null;
      });
    }
    var y = size.height / 2;
    // Each time to another place, or it isn't a movement.
    Future<void> points() => _point(ui.Offset(size.width / 2, y++));
    await theyGo();
    await measures('still', () => _wait(4000));
    for (final mayMove in const [false, true]) {
      _drawn.mayMove = mayMove;
      final moves = [for (final way in OsdMotion.values) _drawn.moves(way)];
      _say('moves', {
        for (final way in OsdMotion.values) way.name: _drawn.moves(way),
      });
      // A weak machine, or one whose person wants less motion: the figures would
      // only say the same again.
      if (mayMove && moves.contains(false)) {
        _say('not measured', {'why': 'nothing moves on this machine'});
        break;
      }
      final how = mayMove ? 'moving' : 'at once';
      await measures('bars, $how', () async {
        for (var i = 0; i < 3; i++) {
          await points();
          await _opens(OsdLayer.buttons);
          await theyGo();
        }
      });
      await measures('panel, $how', () => opensAndCloses(10));
    }
    await theyGo();
    unawaited(points());
    await _wait(90);
    await _shot('40-bars-on-their-way');
    await theyGo();
    unawaited(_key('o'));
    await _wait(90);
    await _shot('41-panel-on-its-way');
    if (await _opens(OsdLayer.panel)) await _closes(OsdLayer.panel);
    await theyGo();
    await _wait(300);
    await _shot('42-nothing-left-of-them');
  }

  /// Always, whatever has happened before.
  Future<void> leaves() async {
    final player = find.byType(PlayerScreen, skipOffstage: false);
    if (player.evaluate().isEmpty) return;
    final mpvs = _playback.engine.window!;
    final from = _clock.elapsedMilliseconds;
    var isUp = await windowManager.isVisible();
    for (var i = 0; i < 4 && !isUp; i++) {
      await _key('ESC');
      for (var n = 0; n < 20 && !isUp; n++) {
        await _wait(50);
        isUp = await windowManager.isVisible();
      }
    }
    _check("the app's window is back", isUp);
    _say('back', {'ms': _clock.elapsedMilliseconds - from});
    // Without a window no frame may come, and a pump waits for one for good.
    if (!isUp) return _endsAnyway(mpvs);
    try {
      await pumpUntil(
        _tester,
        () => player.evaluate().isEmpty,
        what: 'the player to be gone',
        timeout: const Duration(seconds: 20),
      ).timeout(const Duration(seconds: 40));
    } on Object catch (error) {
      _check('the player goes: ${error.runtimeType}', false);
      return _endsAnyway(mpvs);
    }
    _check(
      "mpv's window is gone",
      await _until(() => !mpvs.isVisible, seconds: 15),
    );
    _say('left', {'system': Platform.operatingSystem});
  }

  /// No film stays behind for what the machine does next.
  Future<void> _endsAnyway(EngineWindow mpvs) async {
    await _ask(['stop']);
    await mpvs.hide().timeout(const Duration(seconds: 10), onTimeout: () {});
    await windowManager.show();
  }
}
