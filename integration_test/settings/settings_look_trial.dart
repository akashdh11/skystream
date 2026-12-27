/// What plans 6A and 6B left for real devices (`phase-6/exit.md`, section 3): the
/// window that changes under Settings and under the player over it, the
/// subtitle and player settings seen in a film, and a DNS server that doesn't
/// answer. In the real app, whose films come from this test itself.
///
/// It is no `_test.dart`, since it needs somebody beside it: a script follows
/// its lines, takes the pictures and does what they ask for.
///
/// ```
/// LOOK shot NAME     a picture of the screen, which stands still meanwhile
/// LOOK adb COMMAND   something of the device's own: a turn, its DNS server
/// LOOK ok | WRONG    what was as it should be, or wasn't
/// ```
///
/// A script that doesn't take the device's own DNS server away, as on somebody's
/// phone, has that part left out.
///
/// It is for an app that holds nobody's settings: what it changes there ends at
/// the app's own defaults, and so do the device's turning and its private DNS.
// The printed lines are what the script reads.
// ignore_for_file: avoid_print
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Size;

import 'package:flutter/widgets.dart' show Scrollable, ScrollableState;
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfContext, NfPopoverSurface;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_net/sky_net.dart' show DohProvider, DohSettings;
import 'package:sky_test/sky_test.dart' show findStop, press;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/net/net_providers.dart';
import 'package:skystream/features/player/domain/qoe_log.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart'
    show PlayerStop;
import 'package:skystream/features/player/presentation/screen/player_screen.dart'
    show PlayerScreen, PlayerScreenTestHooks;
import 'package:skystream/features/settings/presentation/player_settings_provider.dart';
import 'package:skystream/features/settings/presentation/settings_page_view.dart'
    show SettingsPageView;
import 'package:skystream/features/settings/presentation/settings_panes.dart'
    show SettingsPanes;
import 'package:skystream/features/settings/settings.dart' show SettingsScreen;
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:window_manager/window_manager.dart' show windowManager;

import '../cloudstream/support.dart';
import '../support/film_binding.dart';
import '../support/plain_film.dart';
import '../support/play_opens.dart';
import '../support/player_controls.dart';

/// Hosts that every device can reach, and that nobody minds being asked. Each is
/// asked once: a second request could go over the connection of the first, which
/// needs no address any more.
const _sites = [
  'example.com',
  'example.net',
  'example.org',
  'www.iana.org',
  'www.debian.org',
  'www.python.org',
  'www.kernel.org',
];

/// Says [line] to whoever follows the walk: in the app's log, and in the file that
/// `LOOK_LOG` names in the environment, for a Mac's app started without a tool.
void _say(String line) {
  print('LOOK $line');
  final log = Platform.environment['LOOK_LOG'];
  if (log == null) return;
  File(log)
      .writeAsStringSync('LOOK $line\n', mode: FileMode.append, flush: true);
}

/// The parts to walk, all of them unless the build names some.
final _parts = const String.fromEnvironment(
  'LOOK_PARTS',
  defaultValue: 'window dns film',
).split(' ');

/// Nobody answers here (RFC 5737).
const _deadHost = '192.0.2.1';

void main() {
  bindForFilms();

  testWidgets(
    'Settings, a film and what changes under them',
    timeout: const Timeout(Duration(minutes: 20)),
    (tester) async {
      final films = await _Films.start();
      await withApp(tester, (container) async {
        final look = _Look(tester, container, films);
        final parts = {
          'window': look.window,
          'dns': look.dns,
          'film': look.film,
        };
        for (final name in _parts) {
          look.check('there is a part "$name"', parts.containsKey(name));
        }
        for (final MapEntry(key: name, value: part) in parts.entries) {
          if (!_parts.contains(name)) continue;
          _say('part $name');
          try {
            await part();
          } on Object catch (error) {
            // The next part is worth something by itself.
            look.check(
              '$name went to its end: ${'$error'.split('\n').first}',
              false,
            );
            await look.home();
          }
        }
        _say('end ${look.wrong.length} wrong');
        expect(look.wrong, isEmpty);
      });
      await films.close();
    },
  );
}

/// The film and its subtitles, from this device to itself.
final class _Films {
  _Films._(this._server);

  static Future<_Films> start() async {
    final films = _Films._(await HttpServer.bind('127.0.0.1', 0));
    films._server.listen(films._answer);
    return films;
  }

  final HttpServer _server;

  String url(String path) => 'http://127.0.0.1:${_server.port}/$path';

  Future<void> close() => _server.close(force: true);

  /// One line for all of the film, in letters that a wrong code page breaks.
  static const _words = 'Harbour lights, 1987\nСвет в гавани';

  static List<int> _subtitle(String words, List<int> Function(String) encode) =>
      encode('1\n00:00:00,000 --> 00:00:39,000\n$words\n');

  /// The code page 1251 of the letters that [_words] has.
  static List<int> _cyrillic(String text) => [
    for (final code in text.runes)
      if (code >= 0x410 && code <= 0x44F) code - 0x410 + 0xC0 else code,
  ];

  Future<void> _answer(HttpRequest request) async {
    final response = request.response;
    final path = request.uri.path;
    if (path == '/film.mp4') {
      final film = plainFilm();
      response.headers
        ..contentType = ContentType('video', 'mp4')
        ..set(HttpHeaders.acceptRangesHeader, 'bytes');
      final range = RegExp(r'bytes=(\d+)-(\d*)')
          .firstMatch(request.headers.value(HttpHeaders.rangeHeader) ?? '');
      var from = 0, to = film.length - 1;
      if (range != null) {
        from = int.parse(range[1]!);
        if (range[2]!.isNotEmpty) to = int.parse(range[2]!).clamp(0, to);
        response.statusCode = HttpStatus.partialContent;
        response.headers.set(
          HttpHeaders.contentRangeHeader,
          'bytes $from-$to/${film.length}',
        );
      }
      response.contentLength = to - from + 1;
      if (request.method != 'HEAD') response.add(film.sublist(from, to + 1));
    } else if (path.endsWith('.srt')) {
      final body = path == '/1251.srt'
          ? _subtitle(_words, _cyrillic)
          : _subtitle(_words, utf8.encode);
      response.contentLength = body.length;
      if (request.method != 'HEAD') response.add(body);
    } else {
      response.statusCode = HttpStatus.notFound;
    }
    await response.close();
  }
}

final class _Look {
  _Look(this._tester, this._container, this._films);

  final WidgetTester _tester;
  final ProviderContainer _container;
  final _Films _films;

  final wrong = <String>[];

  void check(String what, bool isRight) {
    if (!isRight) wrong.add(what);
    _say('${isRight ? 'ok' : 'WRONG'} $what');
  }

  Future<void> _wait([int ms = 500]) =>
      pumpFor(_tester, Duration(milliseconds: ms));

  /// The screen stands still for the picture, longer than a loaded machine needs
  /// to take one.
  Future<void> _shot(String name) async {
    await _wait(800);
    _say('shot $name');
    await _wait(4000);
  }

  Future<bool> _until(bool Function() isSo, {int seconds = 20}) async {
    final watch = Stopwatch()..start();
    while (!isSo()) {
      if (watch.elapsed.inSeconds >= seconds) return false;
      await _wait(100);
    }
    return true;
  }

  // ---- Where the app is ----------------------------------------------------

  Size get _size => _tester.view.physicalSize / _tester.view.devicePixelRatio;

  bool get _isTablet =>
      Platform.isAndroid && _size.shortestSide >= 600 && !_isTv;

  /// A TV has no finger. Settings stands under everything else that shows.
  bool get _isTv =>
      _tester
          .element(find.byType(SettingsScreen, skipOffstage: false).first)
          .nf
          .device ==
      DeviceClass.tv;

  bool get _hasPanes => find.byType(SettingsPanes).evaluate().isNotEmpty;

  /// The page that shows, and how far down it is.
  (String, double) get _place {
    final page = find.byType(SettingsPageView).hitTestable();
    if (page.evaluate().isEmpty) return ('none', 0);
    final view = _tester.widget<SettingsPageView>(page.last);
    final lists = find.descendant(
      of: page.last,
      matching: find.byType(Scrollable),
    );
    final offset = lists.evaluate().isEmpty
        ? 0.0
        : _tester.state<ScrollableState>(lists.first).position.pixels;
    return ('${view.place}', offset);
  }

  /// Moves the open page down, so that there is a place to keep.
  Future<void> _scrollDown() async {
    final page = find.byType(SettingsPageView).hitTestable().last;
    await _tester.drag(page, const Offset(0, -260));
    await _wait(1200);
    check('the page is scrolled down', _place.$2 > 100);
  }

  /// Checks that the page is [was], as far down as it was or as its window lets
  /// it, and gives how far that is. A list that is too far down slides back to its
  /// end first.
  Future<(String, double)> _stays((String, double) was) async {
    await _wait(1500);
    final page = find.byType(SettingsPageView).hitTestable();
    final list = find.descendant(
      of: page.last,
      matching: find.byType(Scrollable),
    );
    final most = _tester
        .state<ScrollableState>(list.first)
        .position
        .maxScrollExtent;
    final down = math.min(was.$2, most);
    check(
      'the same page, as far down: $_place, of $was',
      _place.$1 == was.$1 && (_place.$2 - down).abs() < 1,
    );
    return _place;
  }

  Future<void> home() async {
    for (var i = 0; i < 3 && _playerUp; i++) {
      await press(_tester, 'B');
      await _wait(2000);
    }
    _container.read(appNavigatorProvider).goTab(AppDestination.settings);
    await _wait(1000);
  }

  Future<void> _tap(String stop) async {
    final target = findStop(stop);
    if (!await _until(() => target.evaluate().isNotEmpty)) {
      throw TestFailure('$stop never came');
    }
    await _tester.ensureVisible(target.first);
    await _wait(300);
    await _tester.tap(target.first);
    await _wait(900);
  }

  // ---- The window ----------------------------------------------------------

  Future<void> window() async {
    await home();
    if (_isTablet) await _turns();
    if (Platform.isMacOS || Platform.isWindows || Platform.isLinux) {
      await _minimises();
      await _switchesFullScreen();
    }
  }

  Future<bool> _turn(int to) async {
    final before = _size;
    _say('adb cmd window user-rotation lock $to');
    final hasTurned = await _until(
      () => (_size.width > _size.height) != (before.width > before.height),
      seconds: 30,
    );
    await _wait(1500);
    return hasTurned;
  }

  Future<void> _turns() async {
    await _tap('settings-list.player');
    await _scrollDown();
    // It is in sight before it is tapped, and the page moves no more for it.
    await _tester.ensureVisible(findStop('settings-player.resize-mode').first);
    await _wait();
    var place = _place;
    _say('say $_size, panes $_hasPanes, at $_place');
    await _shot('tablet-1-settings');

    // Under a picker.
    await _tap('settings-player.resize-mode');
    bool isUnder() => find.byType(NfPopoverSurface).evaluate().isNotEmpty;
    check('the picker is open', isUnder());
    check('the tablet turned under the picker', await _turn(1));
    check('the picker is still open', isUnder());
    await _shot('tablet-2-picker-turned');
    check('it turned back', await _turn(0));
    check('the picker is still open', isUnder());
    await press(_tester, 'B');
    await _wait();
    check('one Back closes it', !isUnder());
    place = await _stays(place);

    // Under a film.
    await _open('utf8.srt');
    await _wait(1500);
    final opened = latestOpen();
    final at = _position;
    check('the tablet turned under the film', await _turn(1));
    await _shot('tablet-3-film-turned');
    check(
      'the film goes on',
      await _until(() => _position > at + const Duration(seconds: 5)),
    );
    check('it was not opened anew', identical(latestOpen(), opened));
    check('nothing failed', !_hasFailed);
    await _close();
    _say('say $_size, panes $_hasPanes, at $_place');
    place = await _stays(place);
    await _shot('tablet-4-after-film');
    check('it turned back', await _turn(0));
    await _stays(place);
    _say('say $_size, panes $_hasPanes, at $_place');
    await _shot('tablet-5-back');
    _say('adb cmd window user-rotation free');
  }

  Future<void> _minimises() async {
    await _tap('settings-list.player');
    await _scrollDown();
    final (size, place, panes) = (_size, _place, _hasPanes);
    _say('say $size, panes $panes, at $place');
    // No frame comes meanwhile, so nothing here waits for one.
    await windowManager.minimize();
    await Future<void>.delayed(const Duration(seconds: 3));
    _say('say minimised: ${await windowManager.isMinimized()}');
    await windowManager.restore();
    await Future<void>.delayed(const Duration(seconds: 2));
    await _wait(1500);
    check('the window has its size again: $_size', _size == size);
    check('the same page, as far down', _place == place && _hasPanes == panes);
    await _shot('window-1-restored');
  }

  Future<void> _switchesFullScreen() async {
    final preferences = _container.read(preferencesProvider);
    Future<void> mode(bool on) => preferences.set(PrefKeys.fullScreenMode, on);
    final (size, place) = (_size, _place);
    // Each change comes while the window still moves for the last one.
    for (final pause in [0, 120, 500]) {
      final gap = Duration(milliseconds: pause);
      await mode(true);
      await Future<void>.delayed(gap);
      await mode(false);
      await _wait(6000);
      check(
        'on and off with $pause ms between: a window again',
        !await windowManager.isFullScreen(),
      );
      check('with its size: $_size', _size == size);
    }
    await mode(true);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    await mode(false);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    await mode(true);
    await _wait(6000);
    check('on, off, on: full screen', await windowManager.isFullScreen());
    check('Settings is on its page', _place.$1 == place.$1);
    await _shot('window-2-full');
    await mode(false);
    await _wait(6000);
    check('and a window at the end', !await windowManager.isFullScreen());
    check('with its size: $_size', _size == size);
    await preferences.set(PrefKeys.fullScreenMode, null);
  }

  // ---- The network ---------------------------------------------------------

  int _asked = 0;

  /// How long the app needs for a site it hasn't asked yet, or null if it doesn't
  /// reach it.
  Future<int?> _reaches() async {
    final site = _sites[_asked++];
    final watch = Stopwatch()..start();
    var isThere = false;
    await whilePumping(
      _tester,
      _container
          .read(skyDioProvider)
          .get<Object?>('https://$site/')
          .timeout(const Duration(seconds: 60))
          .then((_) => isThere = true, onError: (Object _) => false),
    );
    return isThere ? watch.elapsedMilliseconds : null;
  }

  Future<bool> _deviceLooksUp() async {
    var isFound = false;
    await whilePumping(
      _tester,
      InternetAddress.lookup('example.com')
          .timeout(const Duration(seconds: 15))
          .then(
            (found) => isFound = found.isNotEmpty,
            onError: (Object _) => false,
          ),
    );
    return isFound;
  }

  /// What the row of the service says when [_deadHost] doesn't answer.
  String get _silent =>
      AppLocalizations.of(_tester.element(find.byType(SettingsPageView).first))!
          .settingsDnsSilent(_deadHost);

  Future<void> dns() async {
    final store = _container.read(dohSettingsStoreProvider);
    _say('say without it: ${await _reaches()} ms');
    try {
      // A service that doesn't answer.
      await store.save(
        const DohSettings(
          enabled: true,
          provider: DohProvider.custom,
          customUrl: 'https://$_deadHost/dns-query',
        ),
      );
      _container.read(appNavigatorProvider).openSettings(SettingsPage.network);
      final first = await _reaches();
      check(
        'a dead service: a site is reached all the same, $first ms',
        first != null,
      );
      check(
        "the row says that it doesn't answer",
        await _until(
          () => find.text(_silent).evaluate().isNotEmpty,
          seconds: 60,
        ),
      );
      await _shot('dns-1-dead-service');
      final second = await _reaches();
      check(
        'and at once from then on, $second ms',
        second != null && second < 5000,
      );
      await store.save(
        const DohSettings(enabled: true, provider: DohProvider.google),
      );
      final other = await _reaches();
      check('another service answers, $other ms', other != null);
      check(
        'and the row no longer says so',
        await _until(() => find.text(_silent).evaluate().isEmpty),
      );
      await _shot('dns-2-google');
      if (Platform.isAndroid) await _withoutDns(store.save);
    } finally {
      await store.save(const DohSettings());
    }
  }

  /// The device's own DNS is one that doesn't answer: Android's private DNS over
  /// a host that isn't there, which it doesn't go round.
  Future<void> _withoutDns(Future<void> Function(DohSettings) save) async {
    _say('adb settings put global private_dns_specifier dns.look.invalid');
    _say('adb settings put global private_dns_mode hostname');
    try {
      var isGone = false;
      for (var i = 0; i < 12 && !isGone; i++) {
        await _wait(2500);
        isGone = !await _deviceLooksUp();
      }
      _say("say the device's own DNS is ${isGone ? 'gone' : 'still there'}");
      if (!isGone) return;
      final over = await _reaches();
      check('over HTTPS a site is reached, $over ms', over != null);
      await save(const DohSettings());
      final without = await _reaches();
      check('without it none is', without == null);
    } finally {
      _say('adb settings delete global private_dns_mode');
      _say('adb settings delete global private_dns_specifier');
      await _until(() => false, seconds: 5);
    }
  }

  // ---- The film ------------------------------------------------------------

  bool get _playerUp =>
      find.byType(PlayerScreen, skipOffstage: false).evaluate().isNotEmpty;

  Duration get _position {
    final screen = find.byType(PlayerScreen, skipOffstage: false);
    if (screen.evaluate().isEmpty) return Duration.zero;
    return (_tester.state(
      screen,
    ) as PlayerScreenTestHooks).debugPlayback.value.position;
  }

  bool get _hasFailed => (QoeLog.latest?.events ?? const <QoeEvent>[]).any(
    (event) =>
        event.kind == QoeEventKind.error || event.kind == QoeEventKind.gaveUp,
  );

  Future<void> _open(String subtitle) async {
    final film = MultimediaItem(
      title: 'Harbour',
      url: 'look://harbour/${DateTime.now().microsecondsSinceEpoch}',
      posterUrl: '',
    );
    final before = latestOpen();
    unawaited(
      _container
          .read(appNavigatorProvider)
          .openPlayer(
            PlayerLaunch(
              item: film,
              videoUrl: film.url,
              preloadedStreams: [
                StreamResult(
                  url: _films.url('film.mp4'),
                  source: 'Harbour',
                  subtitles: [
                    SubtitleFile(
                      url: _films.url(subtitle),
                      label: 'English',
                      lang: 'en',
                    ),
                  ],
                ),
              ],
            ),
          ),
    );
    final begins = await _until(
      () => !identical(latestOpen(), before) && playerHasBegun(_tester),
      seconds: 90,
    );
    if (!begins) throw TestFailure('no film began');
  }

  Future<void> _close() async {
    for (var i = 0; i < 4 && _playerUp; i++) {
      await press(_tester, 'B');
      await _until(() => !_playerUp, seconds: 3);
    }
    check('the player closes', !_playerUp);
  }

  /// The bars go by themselves, and what is under them shows.
  Future<void> _barsGo() => _until(
    () => PlayerStop.values.every(
      (stop) => playerButton(stop).hitTestable().evaluate().isEmpty,
    ),
    seconds: 12,
  );

  Future<void> film() async {
    final settings = _container.read(playerSettingsProvider.notifier);
    final looks = <String, Future<void> Function()>{
      'fresh': () async {},
      'large-yellow-box': () async {
        await settings.setSubtitleSize(60);
        await settings.setSubtitleColor(0xFFFFFF00);
        await settings.setSubtitleBackground(0xFF000000, 0.6);
        await settings.setSubtitleBold(true);
      },
      'small-raised-serif': () async {
        await settings.setSubtitleSize(18);
        await settings.setSubtitleRaise(kSubtitleRaises.last);
        await settings.setSubtitleFont(SubtitleFont.serif);
        await settings.setSubtitleOutline(SubtitleOutline.none);
      },
      'mono-thick-pale': () async {
        await settings.setSubtitleFont(SubtitleFont.monospace);
        await settings.setSubtitleOutline(SubtitleOutline.thick);
        await settings.setSubtitleTextOpacity(0.5);
      },
    };
    try {
      for (final MapEntry(key: name, value: set) in looks.entries) {
        await settings.resetSubtitleSettings();
        await set();
        await home();
        await _tap('settings-list.subtitles');
        await _shot('subtitle-$name-settings');
        await _open('utf8.srt');
        await _barsGo();
        await _shot('subtitle-$name-film');
        await _close();
      }
      await settings.resetSubtitleSettings();
      await settings.setSubtitleEncoding('Windows-1251');
      _say(
        'say the encoding: ${_container.read(playerSettingsProvider).value?.subtitleEncoding}',
      );
      await _open('1251.srt');
      await _barsGo();
      await _shot('subtitle-1251-film');
      await _close();
      await settings.setSubtitleEncoding('');

      await settings.setSubtitleDefault(SubtitleDefault.off);
      await _open('utf8.srt');
      await _barsGo();
      await _shot('subtitle-off-film');
      await _close();
      await settings.setSubtitleDefault(SubtitleDefault.auto);

      // What the player does otherwise.
      await settings.setSeekDuration(20);
      await settings.setShowPlaybackSpeed(false);
      await settings.setDefaultResizeMode('Stretch');
      await _open('utf8.srt');
      check('a hidden button is gone', !playerHas(_tester, PlayerStop.speed));
      await _barsGo();
      final from = _position;
      if (_isTv) {
        await press(_tester, 'R');
      } else {
        final box = _tester.getRect(find.byType(PlayerScreen));
        final side = Offset(box.left + box.width * 0.85, box.center.dy);
        await _tester.tapAt(side);
        await _tester.pump(const Duration(milliseconds: 80));
        await _tester.tapAt(side);
      }
      final jumps = await _until(
        () => _position - from > const Duration(seconds: 18),
        seconds: 6,
      );
      check('one jump goes 20 s: from $from to $_position', jumps);
      await _shot('film-stretch');
      await _close();
      await settings.setShowPlaybackSpeed(true);
      await _open('utf8.srt');
      check('the button is back', playerHas(_tester, PlayerStop.speed));
      await _close();
    } finally {
      await settings.resetSubtitleSettings();
      await settings.setSubtitleEncoding('');
      await settings.setSubtitleDefault(SubtitleDefault.auto);
      await settings.setSeekDuration(10);
      await settings.setShowPlaybackSpeed(true);
      await settings.setDefaultResizeMode('Fit');
    }
  }
}
