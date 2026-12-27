// "No animations", as the system says it, in the film's own window on Windows
// and Linux: every bar, panel, dial, menu and line comes and goes in one
// picture. The spinner alone turns on, as it does in the app's own window.

// These tests read the player's scoped providers from the scope the player's
// own widgets have, which is what the rule asks for.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async';
import 'dart:ui' show AccessibilityFeatures;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show PrefKeys;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/app/desktop/app_binding.dart';
import 'package:skystream/app/desktop/system_access.dart';
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/features/player/application/player_notice.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/presentation/osd/osd_hands.dart';
import 'package:skystream/features/player/presentation/osd/osd_host.dart';
import 'package:skystream/features/player/presentation/osd/osd_player_view.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';

import '../../support/neutral_player_harness.dart';
import '../../support/osd_scene_painter.dart';
import '../../vlc_screen_harness.dart';

/// The app's own binding, as far as it is about this.
class _Binding extends AutomatedTestWidgetsFlutterBinding
    with SystemAccessBinding {}

final class _Computer implements SystemAccessSource {
  final StreamController<SystemAccess> says = StreamController();

  @override
  Stream<SystemAccess> watch() => says.stream;
}

/// Who says that the person wants no animations.
enum _Says {
  nobody,

  /// Flutter's engine, by either of its two flags.
  engineNoAnimations,
  engineLessMotion,

  /// Windows or the Linux desktop, which the app asks itself.
  computer,
}

const _screen = Size(1440, 810);

/// The rest of the picture, where nothing of the controls is.
const _picture = Offset(720, 300);

const _bars = {
  OsdLayer.scrims,
  OsdLayer.title,
  OsdLayer.buttons,
  OsdLayer.times,
};

/// The player's page over a fake mpv, whose window shows a film.
class _Page {
  _Page(this.tester, this._computer);

  final WidgetTester tester;
  final _Computer _computer;
  final engine = FakePlayerEngine(
    capabilities: FakePlayerEngine.everything.copyWith(
      controlsDrawnByEngine: true,
      ownsWindow: true,
      pip: false,
    ),
  );
  FakeEngineOsd get osd => engine.osd!;

  Future<void> show({bool isTv = false}) async {
    await pumpPlayerOn(
      tester,
      engine,
      pushed: true,
      profile: DeviceProfile(isTv: isTv, isDesktopOS: !isTv),
      preloadedStreams: const [
        StreamResult(url: 'https://a.test/one.mkv', source: 'One 1080p'),
        StreamResult(url: 'https://a.test/two.mkv', source: 'Two 720p'),
      ],
    );
    await settle(tester);
    osd.resize(_screen);
    await firstFrame(tester, engine);
  }

  Future<void> say(_Says who) async {
    final AccessibilityFeatures? flags = switch (who) {
      _Says.engineNoAnimations => const FakeAccessibilityFeatures(
        disableAnimations: true,
      ),
      _Says.engineLessMotion => const FakeAccessibilityFeatures(
        reduceMotion: true,
      ),
      _ => null,
    };
    if (flags != null) {
      tester.platformDispatcher.accessibilityFeaturesTestValue = flags;
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
    }
    if (who == _Says.computer) {
      _computer.says.add((isReaderOn: false, wantsLessMotion: true));
    }
    await tester.pump();
  }

  OsdPlayerViewState get _view =>
      tester.state(find.byType(OsdPlayerView)) as OsdPlayerViewState;

  Offset placeOf(String id) {
    for (final scene in _view.scenes.values) {
      for (final (part, by) in partsOf(scene)) {
        if (part is OsdBox && part.id == id) return part.rect.shift(by).center;
      }
    }
    fail('$id is not on the screen');
  }

  void moveTo(Offset at) => osd.move(at.dx, at.dy);

  /// What a click on [stop] draws, once the mouse stands there: that is drawn too.
  Future<Map<OsdLayer, int>> picturesOfClick(PlayerStop stop) async {
    moveTo(placeOf(stop.name));
    await rest(100);
    return picturesOf(() => osd.press('MBTN_LEFT'));
  }

  /// Waits until nothing is on its way.
  Future<void> rest([int milliseconds = 500]) =>
      tester.pump(Duration(milliseconds: milliseconds));

  /// How many pictures each layer is drawn in once [act] is done, but for those
  /// that it leaves alone. It looks more often than a layer that moves is drawn,
  /// for [milliseconds].
  Future<Map<OsdLayer, int>> picturesOf(
    FutureOr<void> Function() act, {
    int milliseconds = 600,
  }) async {
    final last = Map.of(osd.layers);
    final pictures = <OsdLayer, int>{};
    void look() {
      for (final layer in OsdLayer.values) {
        final now = osd.layers[layer.index];
        if (now == last[layer.index]) continue;
        pictures[layer] = (pictures[layer] ?? 0) + 1;
        now == null ? last.remove(layer.index) : last[layer.index] = now;
      }
    }

    await act();
    for (var gone = 0; gone < milliseconds; gone += 10) {
      await tester.pump(const Duration(milliseconds: 10));
      look();
    }
    return pictures;
  }

  /// The pictures of the bars as they go. They do so by themselves once the
  /// mouse has left the window: Escape would leave the film.
  Future<Map<OsdLayer, int>> picturesOfGoing() =>
      picturesOf(osd.leave, milliseconds: 4600);

  bool shows(OsdLayer layer) => osd.layers.containsKey(layer.index);

  Future<void> leave() async {
    await tester.pumpWidget(const SizedBox());
    await rest();
    expect(osd.layers, isEmpty);
  }
}

/// [layers] and nothing that took more than one picture. Of a [click] the buttons
/// may show two: the one that is pressed, and that it no longer is.
Matcher _atOnce(Set<OsdLayer> layers, {bool click = false}) => allOf(
  predicate<Map<OsdLayer, int>>(
    (seen) => layers.every(seen.containsKey),
    'draws $layers',
  ),
  predicate<Map<OsdLayer, int>>(
    (seen) => seen.entries.every(
      (layer) =>
          layer.value == 1 ||
          click && layer.key == OsdLayer.buttons && layer.value == 2,
    ),
    'each in one picture',
  ),
);

/// [layers], each on its way in several pictures.
Matcher _onItsWay(Set<OsdLayer> layers) => predicate<Map<OsdLayer, int>>(
  (seen) => layers.every((layer) => (seen[layer] ?? 0) > 2),
  'takes several pictures for each of $layers',
);

void main() {
  final binding = _Binding();
  late _Computer computer;

  setUpAll(OsdTextMeasurer.load);
  setUp(() {
    installEngineMocks();
    binding.hearSystemAccess(computer = _Computer());
  });
  tearDown(() async {
    removeEngineMocks();
    computer.says.add(nobodyAsked);
    await pumpEventQueue();
  });

  void on(
    String name,
    Future<void> Function(_Page page) body, {
    bool isTv = false,
  }) => testWidgets(name, (tester) async {
    final page = _Page(tester, computer);
    await page.show(isTv: isTv);
    // The controls that came with the picture go again.
    page.osd.leave();
    await page.rest(4000);
    await page.rest();
    expect(page.osd.layers, isEmpty);
    await body(page);
    await page.leave();
  });

  on('where nobody says so, the bars fade and the panel slides', (page) async {
    void wake() => page.moveTo(_picture);
    expect(await page.picturesOf(wake), _onItsWay(_bars));
    expect(await page.picturesOfGoing(), _onItsWay(_bars));
    expect(
      await page.picturesOf(() => page.osd.press('o')),
      _onItsWay({OsdLayer.panel}),
    );
    expect(
      await page.picturesOf(() => page.osd.press('ESC')),
      _onItsWay({OsdLayer.panel}),
    );
  });

  for (final who in _Says.values.skip(1)) {
    on('the bars and the panel are there at once (${who.name})', (page) async {
      await page.say(who);
      expect(
        await page.picturesOf(() => page.moveTo(_picture)),
        _atOnce(_bars),
      );
      expect(await page.picturesOfGoing(), _atOnce(_bars));
      expect(page.osd.layers, isEmpty);
      expect(
        await page.picturesOf(() => page.osd.press('o')),
        _atOnce({OsdLayer.panel}),
      );
      expect(page.shows(OsdLayer.panel), isTrue);
      expect(
        await page.picturesOf(() => page.osd.press('ESC')),
        _atOnce({OsdLayer.panel}),
      );
      expect(page.shows(OsdLayer.panel), isFalse);
    });
  }

  on('on a TV the panel is there at once too', isTv: true, (page) async {
    expect(
      await page.picturesOf(() => page.osd.press('o')),
      _onItsWay({OsdLayer.panel}),
    );
    page.osd.press('ESC');
    await page.rest();
    await page.say(_Says.computer);
    expect(
      await page.picturesOf(() => page.osd.press('o')),
      _atOnce({OsdLayer.panel}),
    );
    expect(
      await page.picturesOf(() => page.osd.press('ESC')),
      _atOnce({OsdLayer.panel}),
    );
  });

  on('said while the panel is on its way, it is there with the next picture', (
    page,
  ) async {
    page.osd.press('o');
    await page.rest(60);
    final pictures = await page.picturesOf(() => page.say(_Says.computer));
    expect(pictures[OsdLayer.panel], 1);
  });

  on('a dial, a name beside the mouse, and what a key has changed', (
    page,
  ) async {
    await page.say(_Says.computer);
    page.moveTo(_picture);
    await page.rest();

    expect(
      await page.picturesOfClick(PlayerStop.speed),
      _atOnce({OsdLayer.dial}, click: true),
    );
    expect(
      await page.picturesOf(() => page.osd.press('ESC')),
      _atOnce({OsdLayer.dial}),
    );
    expect(page.shows(OsdLayer.dial), isFalse);

    page.moveTo(_picture);
    await page.rest();
    page.moveTo(page.placeOf(PlayerStop.speed.name));
    await page.rest(OsdHands.namesAfter.inMilliseconds - 50);
    expect(page.shows(OsdLayer.tip), isFalse);
    expect(await page.picturesOf(() {}), _atOnce({OsdLayer.tip}));
    expect(
      await page.picturesOf(() => page.moveTo(_picture)),
      _atOnce({OsdLayer.tip}),
    );

    expect(
      await page.picturesOf(() => page.osd.press('m')),
      _atOnce({OsdLayer.feedback}),
    );
    expect(page.shows(OsdLayer.feedback), isTrue);
    await page.rest(3000);
    expect(page.shows(OsdLayer.feedback), isFalse);
  });

  on('the menu of a small window', (page) async {
    await page.say(_Says.computer);
    page.osd.resize(const Size(400, 300));
    page.moveTo(const Offset(200, 100));
    await page.rest();
    expect(
      await page.picturesOfClick(PlayerStop.more),
      _atOnce({OsdLayer.menu}, click: true),
    );
    expect(
      await page.picturesOf(() => page.osd.press('ESC')),
      _atOnce({OsdLayer.menu}),
    );
    expect(page.shows(OsdLayer.menu), isFalse);
  });

  on('what the player says in passing, its figures, and what it asks', (
    page,
  ) async {
    await page.say(_Says.computer);
    final host =
        page.tester.state(find.byType(PlayerScreen)) as PlayerSessionHost;
    expect(
      await page.picturesOf(() => host.showToast(const SourceRestoredNotice())),
      _atOnce({OsdLayer.toast}),
    );
    expect(page.shows(OsdLayer.toast), isTrue);
    await page.rest(10000);
    expect(page.shows(OsdLayer.toast), isFalse);

    page.engine.statsNow = const PlaybackStats(route: 'mpv', droppedFrames: 3);
    final settings = ProviderScope.containerOf(
      page.tester.element(find.byType(PlayerScreen)),
    ).read(preferencesProvider);
    expect(
      await page.picturesOf(
        () => settings.set(PrefKeys.playerStatsOverlay, true),
      ),
      _atOnce({OsdLayer.figures}),
    );
    expect(page.shows(OsdLayer.figures), isTrue);
    // Its key takes them away.
    expect(
      await page.picturesOf(() => page.osd.press('i')),
      _atOnce({OsdLayer.figures}),
    );
    expect(page.shows(OsdLayer.figures), isFalse);

    // The film is over.
    await report(page.tester, page.engine, position: filmLength);
    expect(await page.picturesOf(page.engine.end), _atOnce({OsdLayer.prompts}));
    expect(page.shows(OsdLayer.prompts), isTrue);
  });

  on('the spinner alone turns on: it says that something goes on', (
    page,
  ) async {
    await page.say(_Says.computer);
    final waits = await page.picturesOf(
      () => report(page.tester, page.engine, state: PlaybackState.buffering),
    );
    if (!waits.containsKey(OsdLayer.spinner)) await page.rest(1500);
    final turns = await page.picturesOf(() {});
    expect(turns[OsdLayer.spinner], greaterThan(8));
    expect({...turns}..remove(OsdLayer.spinner), isEmpty);
  });
}
