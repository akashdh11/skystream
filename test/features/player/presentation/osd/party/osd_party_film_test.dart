// A party over a film in mpv's own window: when its messages show and when they
// don't, how its panel gets on with everything else there, and what a screen
// reader hears. Without a party nothing of it exists.
import 'dart:async';

import 'package:flutter/painting.dart';
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfToast;
import 'package:sky_core/sky_core.dart' show MultimediaItem;
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/playback/running_film.dart';
import 'package:skystream/common/playback/window_party.dart';
import 'package:skystream/features/player/application/panel_data.dart';
import 'package:skystream/features/player/application/player_controller.dart';
import 'package:skystream/features/player/application/player_session.dart';
import 'package:skystream/features/player/application/player_ui_controller.dart'
    show ChromeMode;
import 'package:skystream/features/player/data/player_platform_service.dart';
import 'package:skystream/features/player/presentation/film_controls.dart';
import 'package:skystream/features/player/presentation/osd/osd_film.dart';
import 'package:skystream/features/player/presentation/osd/osd_focus.dart';
import 'package:skystream/features/player/presentation/osd/osd_host.dart';
import 'package:skystream/features/player/presentation/osd/osd_speech.dart';
import 'package:skystream/features/player/presentation/screen/panel/panel_host.dart'
    show PanelParts;
import 'package:skystream/features/player/presentation/view_models/player_dial.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/skip/data/skip_service.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../../../../support/fake_running_film.dart';
import '../../../support/film_session.dart';
import '../../../support/neutral_player_harness.dart';
import '../../../support/osd_corner.dart';
import '../../../support/osd_panel_app.dart';
import '../../../support/osd_scene_painter.dart';
import '../../../vlc_screen_harness.dart';
import 'stand_in_party.dart';

final _l10n = lookupAppLocalizations(const Locale('en'));

class _Film extends FilmSession implements ControlsWindow {
  _Film({this.party, this.isLive = false, super.episode, super.segments})
    : super(
        PlayerFormFactor.desktop,
        capabilities: FakePlayerEngine.everything.copyWith(
          controlsDrawnByEngine: true,
          ownsWindow: true,
          pip: false,
        ),
      );

  final StandInParty? party;
  final bool isLive;
  final focus = OsdFocus(direction: () => TextDirection.ltr);
  late final FilmControls film;
  late final OsdFilm drawn;
  FakeEngineOsd get osd => engine.osd!;

  late final running = FakeRunningFilm(
    FilmNow(
      isLive: isLive,
      item: MultimediaItem(title: 'Glass Harbor', url: 'here', posterUrl: ''),
    ),
  );

  /// What was said, and shown as a toast.
  final _said = <String>[];
  final shown = <String>[];
  int left = 0;
  late final speech = OsdSpeech(say: _said.add, back: () => 'Back');
  List<String> get heard {
    final said = [..._said];
    _said.clear();
    return said;
  }

  Future<void> show(WidgetTester tester) async {
    make();
    await play(tester);
    osd.resize(const Size(1440, 810));
    film = FilmControls(
      session: session,
      controller: PlayerController(session),
      ui: ui,
      focus: focus,
      window: this,
      l10n: _l10n,
      playsNext: () => true,
      setRemaining: (_) {},
      systemVolume: () => volume,
      brightness: QuietBrightness(),
    );
    drawn = OsdFilm(
      film,
      focus,
      osd: osd,
      window: engine.window,
      app: StandInApp(),
      words: (
        l10n: _l10n,
        back: 'Back',
        direction: TextDirection.ltr,
        scaler: TextScaler.noScaling,
      ),
      moves: (_) => false,
      onKey: speech.key,
      party: party,
      running: () => running,
      say: (NfToast toast) => shown.add(toast.message),
    );
    speech.film(film, focus, drawn);
    await rest(tester);
  }

  @override
  Future<void> openPanel(PlayerPanelTab tab) => drawn.openPanel(
    PanelParts(
      playback: session.playback,
      actions: film.controller,
      data: session.panelData,
    ),
    app: panelAppOf(container),
    tab: tab,
  );

  @override
  bool get hasRoomBeside => false;

  @override
  Future<void> openParty() => drawn.openParty();

  @override
  Future<void> openDial(PlayerDial dial) => drawn.openDial(dial);

  @override
  void leave() => left++;

  Future<void> rest(WidgetTester tester) =>
      tester.pump(const Duration(milliseconds: 400));

  Future<void> key(WidgetTester tester, String key, {String? text}) async {
    osd.press(key, text: text);
    await tester.idle();
    await tester.pump(const Duration(milliseconds: 40));
  }

  bool shows(OsdLayer layer) => osd.layers.containsKey(layer.index);

  /// The box that has the most of what [layer] shows.
  Rect? boxOf(OsdLayer layer) => drawn.scenes[layer] == null
      ? null
      : partsOf(drawn.scenes[layer]!)
            .where((it) => it.$1 is OsdBox)
            .map((it) => (it.$1 as OsdBox).rect.shift(it.$2))
            .firstOrNull;

  Future<void> hide(WidgetTester tester) async {
    osd.leave();
    await tester.pump(const Duration(seconds: 4));
    await rest(tester);
    expect(film.mode.value, ChromeMode.hidden);
  }

  /// What draws it goes, once.
  void go() {
    if (_isGone) return;
    _isGone = true;
    speech.leave();
    drawn.dispose();
  }

  bool _isGone = false;

  Future<void> close(WidgetTester tester) async {
    go();
    expect(osd.layers, isEmpty);
    film.dispose();
    focus.dispose();
    running.dispose();
    expect(party?.heardBy ?? 0, 0);
    await dispose(tester);
  }
}

void _test(
  String name,
  _Film Function() make,
  Future<void> Function(WidgetTester tester, _Film film) body,
) => testWidgets(name, (tester) async {
  final film = make();
  await film.show(tester);
  await body(tester, film);
  await film.close(tester);
  expect(SchedulerBinding.instance.hasScheduledFrame, isFalse);
});

_Film _alone() => _Film();
_Film _together() => _Film(party: StandInParty.runs());

PartyGlimpse _hello([int number = 1]) =>
    PartyGlimpse(chats: [said(number, 'Hello')]);

const _waits = PartyGlimpse(sign: 'Waiting for Ravi', signFace: raviLook);

void main() {
  setUpAll(OsdTextMeasurer.load);
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  group('over the film', () {
    _test('are the messages, with the bars and without them', _together, (
      tester,
      film,
    ) async {
      await film.hide(tester);
      expect(film.osd.layers, isEmpty);
      film.party!.seen = _hello();
      await film.rest(tester);
      expect(film.osd.layers.keys, [OsdLayer.party.index]);
      final low = film.boxOf(OsdLayer.party)!;
      film.ui.chrome.poke();
      await film.rest(tester);
      expect(film.boxOf(OsdLayer.party)!.bottom, lessThan(low.bottom));
      film.party!.seen = const PartyGlimpse();
      await film.rest(tester);
      expect(film.shows(OsdLayer.party), isFalse);
    });

    _test('is the sign, which makes room for what the player says', _together, (
      tester,
      film,
    ) async {
      await film.hide(tester);
      film.party!.seen = _waits;
      await film.rest(tester);
      final alone = film.boxOf(OsdLayer.party)!;
      await film.key(tester, 'm');
      await film.rest(tester);
      expect(film.shows(OsdLayer.feedback), isTrue);
      expect(film.boxOf(OsdLayer.party)!.top, greaterThan(alone.bottom));
    });

    _test('is nothing while a panel is open', _together, (tester, film) async {
      film.party!.seen = _hello();
      await film.rest(tester);
      expect(film.shows(OsdLayer.party), isTrue);
      unawaited(film.openPanel(PlayerPanelTab.audio));
      await film.rest(tester);
      expect(film.shows(OsdLayer.panel), isTrue);
      expect(film.shows(OsdLayer.party), isFalse);
      await film.key(tester, 'ESC');
      await film.rest(tester);
      expect(film.shows(OsdLayer.party), isTrue);
      unawaited(film.drawn.openParty());
      await film.rest(tester);
      expect(film.shows(OsdLayer.partyPanel), isTrue);
      expect(film.shows(OsdLayer.party), isFalse);
    });

    _test('is nothing once the film is over', _together, (tester, film) async {
      await film.hide(tester);
      film.party!.seen = _hello();
      await film.rest(tester);
      await report(tester, film.engine, position: filmLength);
      film.engine.end();
      await film.rest(tester);
      expect(film.shows(OsdLayer.party), isFalse);
    });

    _test(
      'is nothing on a channel that is live',
      () => _Film(party: StandInParty.runs(), isLive: true),
      (tester, film) async {
        film.party!.seen = _hello();
        await film.rest(tester);
        expect(film.shows(OsdLayer.party), isFalse);
      },
    );

    _test('is nothing in a window without room', _together, (
      tester,
      film,
    ) async {
      film.party!.seen = _hello();
      film.osd.resize(const Size(200, 110));
      await film.rest(tester);
      expect(film.shows(OsdLayer.party), isFalse);
    });

    _test(
      'keeps above the button that skips',
      () => _Film(
        party: StandInParty.runs(),
        episode: firstEpisode,
        segments: [
          SkipSegment(startTime: 60, endTime: 120, type: SkipType.intro),
        ],
      ),
      (tester, film) async {
        await film.hide(tester);
        film.party!.seen = _hello();
        await film.rest(tester);
        final low = film.boxOf(OsdLayer.party)!;
        await report(
          tester,
          film.engine,
          position: const Duration(seconds: 61),
        );
        await film.rest(tester);
        final skip = partsOf(film.drawn.scenes[OsdLayer.prompts]!)
            .where((it) => it.$1.id == PlayerStop.skip.name)
            .map((it) => (it.$1 as OsdBox).rect)
            .first;
        final over = film.boxOf(OsdLayer.party)!;
        expect(over.bottom, lessThan(low.bottom));
        expect(over.bottom, lessThanOrEqualTo(skip.top));
      },
    );

    _test(
      'and above the next episode\'s card',
      () => _Film(party: StandInParty.runs(), episode: firstEpisode),
      (tester, film) async {
        await film.hide(tester);
        await report(
          tester,
          film.engine,
          position: filmLength - const Duration(seconds: 10),
        );
        await film.rest(tester);
        film.party!.seen = _hello();
        await film.rest(tester);
        final card = film.boxOf(OsdLayer.prompts)!;
        final said = film.boxOf(OsdLayer.party)!;
        expect(said.overlaps(card), isFalse, reason: '$said and $card');
      },
    );
  });

  group('its panel', () {
    _test('has the keys, and gives them back', _together, (tester, film) async {
      unawaited(film.drawn.openParty());
      await film.rest(tester);
      film.engine.calls.clear();
      for (final letter in ['f', 'm', 'k']) {
        await film.key(tester, letter, text: letter);
      }
      await film.key(tester, 'SPACE', text: ' ');
      expect(film.engine.calls, isEmpty);
      expect(film.asked, isEmpty);
      await film.key(tester, 'ENTER');
      expect(film.party!.told, ['write fmk ']);
      await film.key(tester, 'ESC');
      expect(film.drawn.hasPanel, isFalse);
      expect(film.left, 0);
      await film.key(tester, 'k');
      expect(film.engine.calls, isNotEmpty);
    });

    _test('is open beside no other', _together, (tester, film) async {
      unawaited(film.openPanel(PlayerPanelTab.audio));
      await film.rest(tester);
      unawaited(film.drawn.openParty());
      await film.rest(tester);
      expect(film.shows(OsdLayer.panel), isFalse);
      expect(film.shows(OsdLayer.partyPanel), isTrue);
      expect(film.drawn.hasPanel, isTrue);
      unawaited(film.openPanel(PlayerPanelTab.audio));
      await film.rest(tester);
      expect(film.shows(OsdLayer.panel), isTrue);
      expect(film.shows(OsdLayer.partyPanel), isFalse);
    });

    _test('keeps the pointer, and the lines clear of it', _together, (
      tester,
      film,
    ) async {
      await film.hide(tester);
      film.engine.calls.clear();
      film.osd.calls.clear();
      unawaited(film.drawn.openParty());
      await film.rest(tester);
      expect(film.osd.calls, contains('pointer:never'));
      expect(
        film.engine.calls.where((call) => call.startsWith('insets:')),
        isNotEmpty,
      );
    });

    _test('ends its future as the film goes', _together, (tester, film) async {
      var hasEnded = false;
      unawaited(film.drawn.openParty().then((_) => hasEnded = true));
      await film.rest(tester);
      film.go();
      await tester.idle();
      expect(hasEnded, isTrue);
    });

    _test(
      'begins with the film that runs, and says what was copied',
      () {
        return _Film(party: StandInParty());
      },
      (tester, film) async {
        unawaited(film.drawn.openParty());
        await film.rest(tester);
        await film.key(tester, 'ENTER');
        expect(film.party!.told, ['begin Glass Harbor, Mira']);
        film.party!.now = StandInParty.running();
        await film.rest(tester);
        await film.key(tester, 'ENTER');
        expect(film.shown, ['Copied to clipboard']);
      },
    );
  });

  group('a screen reader hears', () {
    _test('a message and the sign, each once', _together, (tester, film) async {
      await tester.pump(const Duration(seconds: 2));
      film.heard;
      film.party!.seen = _hello();
      await tester.pump(const Duration(seconds: 1));
      expect(film.heard, ['Ravi: Hello']);
      film.party!.seen = PartyGlimpse(
        sign: 'Waiting for Ravi',
        signFace: raviLook,
        chats: [said(1, 'Hello')],
      );
      await tester.pump(const Duration(seconds: 1));
      expect(film.heard, ['Waiting for Ravi']);
      // The same once more, and a line that nobody wrote.
      film.party!.seen = PartyGlimpse(
        chats: [
          said(1, 'Hello'),
          said(2, 'Hello'),
          said(3, 'Ravi paused for everyone', name: null),
        ],
      );
      await tester.pump(const Duration(seconds: 1));
      expect(film.heard, ['Ravi: Hello\nRavi paused for everyone']);
      film.party!.seen = const PartyGlimpse();
      await tester.pump(const Duration(seconds: 1));
      expect(film.heard, isEmpty);
    });

    _test('each of three that come one after the other', _together, (
      tester,
      film,
    ) async {
      await tester.pump(const Duration(seconds: 2));
      film.heard;
      final chats = <PartySaid>[];
      for (var i = 1; i < 4; i++) {
        chats.add(said(i, 'Number $i'));
        film.party!.seen = PartyGlimpse(chats: [...chats]);
        await tester.pump(const Duration(milliseconds: 150));
      }
      await tester.pump(const Duration(seconds: 1));
      final heard = film.heard.join('\n');
      for (var i = 1; i < 4; i++) {
        expect(
          'Number $i'.allMatches(heard),
          hasLength(1),
          reason: 'number $i of: $heard',
        );
      }
    });

    _test('the panel, what has the focus, and a message in it', _together, (
      tester,
      film,
    ) async {
      await film.key(tester, 'TAB');
      await tester.pump(const Duration(seconds: 2));
      film.heard;
      unawaited(film.drawn.openParty());
      await tester.pump(const Duration(seconds: 1));
      final opened = film.heard;
      expect(opened.first, 'Watch party');
      expect(opened, contains('Message'));
      await film.key(tester, 'TAB');
      await tester.pump(const Duration(seconds: 1));
      expect(film.heard, ['Send']);
      film.party!.seen = _hello();
      await tester.pump(const Duration(seconds: 1));
      expect(film.heard, ['Ravi: Hello']);
    });
  });

  group('without a party', () {
    _test('there is nothing to open, and no layer', _alone, (
      tester,
      film,
    ) async {
      await film.drawn.openParty();
      await film.rest(tester);
      expect(film.drawn.hasPanel, isFalse);
      expect(film.drawn.party, isNull);
      expect(
        film.drawn.scenes.keys,
        isNot(
          anyElement(
            isIn([OsdLayer.party, OsdLayer.partyPanel, OsdLayer.partyWaits]),
          ),
        ),
      );
    });

    _test(
      'while none runs, one listens and nothing is drawn',
      () {
        return _Film(party: StandInParty());
      },
      (tester, film) async {
        await film.hide(tester);
        expect(film.osd.layers, isEmpty);
        expect(film.party!.heardBy, 1);
      },
    );
  });
}
