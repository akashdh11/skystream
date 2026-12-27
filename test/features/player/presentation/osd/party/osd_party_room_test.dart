// The party's panel beside the film in mpv's own window: the film and all that lies
// over it have the rest of the window, and each side gets what is meant for it.

// These tests read the player's scoped providers from the scope the player's
// own widgets have, which is what the rule asks for.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show Episode, StreamResult;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/playback/film_party.dart';
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/common/playback/window_party.dart';
import 'package:skystream/core/providers/device_info_provider.dart'
    show DeviceProfile;
import 'package:skystream/features/player/application/panel_data.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/presentation/osd/osd_host.dart';
import 'package:skystream/features/player/presentation/osd/osd_player_view.dart';
import 'package:skystream/features/player/presentation/screen/party/party_room.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';

import '../../../support/neutral_player_harness.dart';
import '../../../support/osd_scene_painter.dart';
import '../../../vlc_screen_harness.dart';
import 'stand_in_party.dart';

const _screen = Size(1440, 810);
const double _taken = PartyRoom.width;

/// Only what the film's own window asks of it.
class _Party extends ChangeNotifier implements FilmParty {
  bool canBe = true;

  @override
  bool get isOn => true;

  @override
  bool isFor(FilmNow film) => canBe;

  void turns({required bool canBe}) {
    this.canBe = canBe;
    notifyListeners();
  }

  @override
  Widget panel(
    BuildContext context,
    RunningFilm film, {
    required VoidCallback close,
  }) => const SizedBox();

  @override
  Widget? messages(BuildContext context, RunningFilm film) => null;

  @override
  Widget? sign(BuildContext context, RunningFilm film) => null;
}

class _Player {
  _Player(this.tester);

  final WidgetTester tester;
  final engine = FakePlayerEngine(
    capabilities: FakePlayerEngine.everything.copyWith(
      controlsDrawnByEngine: true,
      ownsWindow: true,
      pip: false,
    ),
  );
  final party = _Party();
  final drawn = StandInParty.runs(chats: [said(1, 'Hello')]);

  FakeEngineOsd get osd => engine.osd!;
  OsdPlayerViewState get view =>
      tester.state<OsdPlayerViewState>(find.byType(OsdPlayerView));

  Future<void> open({
    Size window = _screen,
    Episode? episode,
    bool isMirrored = false,
    List<StreamResult>? streams,
  }) async {
    addTearDown(party.dispose);
    addTearDown(drawn.dispose);
    if (isMirrored) {
      tester.platformDispatcher.localesTestValue = const [Locale('ar')];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    }
    await pumpPlayerOn(
      tester,
      engine,
      pushed: true,
      isTv: false,
      profile: const DeviceProfile(isDesktopOS: true),
      window: window,
      episode: episode,
      preloadedStreams: streams,
      overrides: [
        filmPartyProvider.overrideWithValue(party),
        windowPartyProvider.overrideWithValue(drawn),
      ],
    );
    await settle(tester);
    osd.resize(_screen);
    await firstFrame(tester, engine);
    osd.move(700, 300);
    await rest();
    osd.calls.clear();
    engine.calls.clear();
  }

  Future<void> rest() => tester.pump(const Duration(milliseconds: 400));

  Future<void> key(String key, {String? text}) async {
    osd.press(key, text: text);
    await rest();
  }

  Rect? placeOf(String id) => view.scenes.values
      .expand(partsOf)
      .where((found) => found.$1.id == id)
      .map(
        (found) => switch (found.$1) {
          OsdBox(:final rect) ||
          OsdTextField(:final rect) ||
          OsdSeekBar(:final rect) => rect.shift(found.$2),
          _ => null,
        },
      )
      .nonNulls
      .firstOrNull;

  Future<void> clickAt(Offset at) async {
    osd
      ..move(at.dx, at.dy)
      ..press('MBTN_LEFT');
    await rest();
  }

  Future<void> click(String id) async {
    expect(placeOf(id), isNotNull, reason: '$id is on the screen');
    await clickAt(placeOf(id)!.center);
  }

  /// Opens it by its button in the bars.
  Future<void> openRoom() => click(PlayerStop.people.name);

  bool get isUp => osd.layers.containsKey(OsdLayer.partyRoom.index);

  /// Whether the mouse was hidden since [open], or null where nothing was told.
  bool? get isPointerHidden => switch (osd.calls
      .where((call) => call.startsWith('pointer:'))
      .lastOrNull) {
    null => null,
    final call => call == 'pointer:0',
  };

  List<String> get pictures => [
    for (final call in osd.calls)
      if (call.startsWith('picture:')) call,
  ];

  /// The layers on which something else is drawn than what they show now.
  List<OsdLayer> get outOfDate {
    final now = view.scenes;
    return [
      for (final layer in OsdLayer.values)
        if ((osd.layers[layer.index] ?? '') !=
            switch (now[layer]) {
              null => '',
              final scene => renderScene(scene, OsdTextMeasurer.loaded!),
            })
          layer,
    ];
  }

  /// How far the film's own part of the window is filled, by layer.
  Map<OsdLayer, (double, double)> get reach => {
    for (final MapEntry(key: layer, value: scene) in view.scenes.entries)
      if (!layer.hasScreen)
        layer: partsOf(scene)
            .map(
              (found) => switch (found.$1) {
                OsdBox(:final rect) ||
                OsdGradient(:final rect) ||
                OsdSeekBar(:final rect) => rect.shift(found.$2),
                _ => null,
              },
            )
            .nonNulls
            .fold(
              (double.infinity, 0),
              (all, rect) => (
                all.$1 < rect.left ? all.$1 : rect.left,
                all.$2 > rect.right ? all.$2 : rect.right,
              ),
            ),
  };
}

void main() {
  setUpAll(OsdTextMeasurer.load);
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  void test(String name, Future<void> Function(_Player player) body) =>
      testWidgets(name, (tester) async {
        final player = _Player(tester);
        await body(player);
        await tester.pumpWidget(const SizedBox());
        expect(player.drawn.heardBy, 0);
      });

  test('the film and all that lies over it leave them their part', (it) async {
    await it.open();
    expect(it.isUp, isFalse);
    expect(it.reach[OsdLayer.scrims]?.$2, _screen.width);

    await it.openRoom();
    expect(it.isUp, isTrue);
    expect(it.pictures, ['picture:0.0:${_taken / _screen.width}']);
    expect(it.placeOf('party.ground')?.left, _screen.width - _taken);
    expect(it.reach.keys, contains(OsdLayer.buttons));
    for (final MapEntry(key: layer, value: (left, right)) in it.reach.entries) {
      expect(left, greaterThanOrEqualTo(0), reason: '$layer');
      expect(
        right,
        lessThanOrEqualTo(_screen.width - _taken),
        reason: '$layer',
      );
    }
    // It goes on playing, and its bars stay.
    expect(it.engine.calls, isNot(contains('pause')));

    await it.openRoom();
    expect(it.isUp, isFalse);
    expect(it.pictures.last, 'picture:0.0:0.0');
    expect(it.reach[OsdLayer.scrims]?.$2, _screen.width);
  });

  test('all of it is drawn anew, the first time as well', (it) async {
    await it.open();
    expect(it.outOfDate, isEmpty);
    for (final isUp in [true, false, true]) {
      await it.openRoom();
      expect(it.isUp, isUp);
      expect(it.outOfDate, isEmpty, reason: 'up: $isUp');
    }
  });

  test('where the script runs from the right they stand on the left', (
    it,
  ) async {
    await it.open(isMirrored: true);
    await it.openRoom();
    expect(it.pictures, ['picture:${_taken / _screen.width}:0.0']);
    expect(it.placeOf('party.ground'), const Rect.fromLTWH(0, 0, _taken, 810));
    for (final MapEntry(key: layer, value: (left, right)) in it.reach.entries) {
      expect(left, greaterThanOrEqualTo(_taken), reason: '$layer');
      expect(right, lessThanOrEqualTo(_screen.width), reason: '$layer');
    }

    // The mouse is where it is seen to be.
    final bar = it.placeOf(PlayerStop.seekBar.name)!;
    await it.clickAt(bar.center);
    final place = it.engine.calls
        .firstWhere((call) => call.startsWith('seek:'))
        .split(':')[1];
    expect(
      int.parse(place),
      closeTo(filmLength.inMilliseconds / 2, 60000),
      reason: 'the middle of the bar',
    );
  });

  test('the keys are theirs once the viewer writes there', (it) async {
    await it.open();
    await it.openRoom();
    await it.key('SPACE', text: ' ');
    expect(it.engine.calls, ['pause'], reason: 'the film has them still');

    await it.click('party.message');
    it.engine.calls.clear();
    await it.key('m', text: 'm');
    await it.key('SPACE', text: ' ');
    await it.key('ENTER');
    expect(it.drawn.told, ['write m ']);
    expect(it.engine.calls, isEmpty);
    // Those that only play it stay the film's.
    await it.key('PLAY');
    expect(it.engine.calls, ['play']);

    // A press on the film gives them back.
    await it.clickAt(const Offset(500, 300));
    it.engine.calls.clear();
    await it.key('SPACE', text: ' ');
    expect(it.engine.calls, hasLength(1));
    expect(it.drawn.told, hasLength(1));

    // From there Escape closes it as Back does, and leaves nothing else.
    await it.key('ESC');
    expect(it.isUp, isFalse);
    expect(find.byType(OsdPlayerView), findsOneWidget);
  });

  test('a key that opens it is in it at once, and Escape closes it there', (
    it,
  ) async {
    await it.open();
    final film = it.view.film!;
    await it.key('DOWN');
    for (var i = 0; it.view.focused != PlayerStop.people; i++) {
      expect(i, lessThan(30), reason: 'the way to the button');
      await it.key('TAB');
    }
    await it.key('ENTER');
    expect(it.isUp, isTrue);
    await it.key('h', text: 'h');
    await it.key('ENTER');
    expect(it.drawn.told, ['write h']);

    // The key that opened it holds nothing up there.
    it.osd.leave();
    await it.tester.pump(const Duration(seconds: 4));
    await it.rest();
    expect(film.mode.value, ChromeMode.hidden);

    await it.key('ESC');
    expect(it.isUp, isFalse);
    expect(find.byType(OsdPlayerView), findsOneWidget);
  });

  test('its own button closes it, and leaving the party does', (it) async {
    await it.open();
    await it.openRoom();
    await it.click('party.close');
    expect(it.isUp, isFalse);
    expect(it.pictures.last, 'picture:0.0:0.0');

    await it.openRoom();
    await it.click('party.faces');
    await it.click('party.leave');
    expect(it.drawn.told, ['leave']);
    expect(it.isUp, isFalse);
  });

  test('the mouse is seen there, also without the bars', (it) async {
    await it.open();
    await it.openRoom();
    it.osd.move(_screen.width - 100, 500);
    await it.tester.pump(const Duration(seconds: 4));
    await it.rest();
    expect(it.view.film!.mode.value, ChromeMode.hidden);
    expect(it.isPointerHidden, isNot(true), reason: 'over the panel');
    it.osd.move(500, 500);
    await it.tester.pump(const Duration(seconds: 4));
    await it.rest();
    expect(it.isPointerHidden, isTrue, reason: 'over the film');
    it.osd.move(_screen.width - 100, 500);
    await it.rest();
    expect(it.isPointerHidden, isFalse, reason: 'and back');
  });

  test('what they say stands in the panel alone, and the sign over the film', (
    it,
  ) async {
    await it.open();
    it.drawn.seen = PartyGlimpse(
      sign: 'Waiting for Ravi',
      chats: [said(2, 'Wait')],
    );
    await it.rest();
    List<String> words() => [
      for (final (part, _) in partsOf(it.view.scenes[OsdLayer.party]!))
        if (part case OsdText(:final text, :final more))
          text + more.map((span) => span.text).join(),
    ];
    expect(words().join(' '), allOf(contains('Waiting'), contains('Wait')));
    expect(words(), hasLength(2));

    await it.openRoom();
    expect(words().single, contains('Waiting for Ravi'));
    final (_, right) = it.reach[OsdLayer.party]!;
    expect(right, lessThan(_screen.width - _taken));
  });

  test('the options panel lies over it, and the lines keep off both', (
    it,
  ) async {
    await it.open();
    await it.openRoom();
    it.engine.calls.clear();
    unawaited(it.view.openPanel(PlayerPanelTab.audio));
    await it.rest();
    final panel = it.placeOf('panel.ground')!;
    expect(panel.right, _screen.width);
    expect(panel.width, 400);
    // It is as wide as the room, which the lines keep out of already.
    expect(
      it.engine.calls.where((call) => call.startsWith('insets:')),
      everyElement(endsWith(':0.0:0.0')),
    );
    // A press on what is under it closes the panel, and no more.
    await it.clickAt(const Offset(500, 300));
    expect(it.placeOf('panel.ground'), isNull);
    expect(it.isUp, isTrue);
  });

  test('pulled narrow the window is the film\'s alone again', (it) async {
    await it.open();
    await it.openRoom();
    it.osd.resize(const Size(880, 600));
    await it.rest();
    expect(it.isUp, isFalse);
    expect(it.pictures.last, 'picture:0.0:0.0');

    // There the panel lies over the film.
    it.osd.move(300, 300);
    await it.rest();
    unawaited(it.view.openParty());
    await it.rest();
    expect(it.osd.layers.keys, contains(OsdLayer.partyPanel.index));
    expect(it.isUp, isFalse);
    await it.key('ESC');
    expect(it.osd.layers.keys, isNot(contains(OsdLayer.partyPanel.index)));
  });

  test('a screen with more pixels to a dp gives them more', (it) async {
    await it.open();
    it.osd
      ..rescale(1.5)
      ..resize(const Size(2160, 1215));
    await it.rest();
    it.osd.move(700, 300);
    await it.rest();
    await it.openRoom();
    expect(it.pictures, ['picture:0.0:${1.5 * _taken / 2160}']);
    expect(it.placeOf('party.ground')?.left, 2160 - 1.5 * _taken);
  });

  test('where the film can\'t be watched together they are gone', (it) async {
    await it.open();
    await it.openRoom();
    it.party.turns(canBe: false);
    await it.rest();
    expect(it.isUp, isFalse);
    expect(it.pictures.last, 'picture:0.0:0.0');
  });

  test('they stay while another source is opened', (it) async {
    await it.open(
      streams: const [
        StreamResult(url: 'https://a.test/one.mkv', source: 'One 1080p'),
        StreamResult(url: 'https://a.test/two.mkv', source: 'Two 720p'),
      ],
    );
    await it.openRoom();
    it.osd.calls.clear();
    it.engine.fail(FailureKind.decoder);
    await settle(it.tester);
    expect(it.view.film, isNull, reason: 'the first one is over');
    expect(it.isUp, isTrue, reason: 'between two videos');
    expect(it.pictures, isEmpty);
  });

  for (final isBetween in [true, false]) {
    final where = isBetween ? 'between two videos' : 'in the next video';
    test('gone $where they leave it all of the window', (it) async {
      await it.open(
        streams: const [
          StreamResult(url: 'https://a.test/one.mkv', source: 'One 1080p'),
          StreamResult(url: 'https://a.test/two.mkv', source: 'Two 720p'),
        ],
      );
      await it.openRoom();
      it.engine.fail(FailureKind.decoder);
      await settle(it.tester);
      if (!isBetween) await firstFrame(it.tester, it.engine);
      expect(it.view.film == null, isBetween);
      expect(it.isUp, isTrue);
      expect(it.outOfDate, isEmpty);

      // Not by the mouse, which the panel would hear of first.
      it.party.turns(canBe: false);
      await it.rest();
      expect(it.isUp, isFalse);
      expect(it.outOfDate, isEmpty);
    });
  }
}
