// The first film after the app starts is there before the fonts that its screen
// is measured with. Nothing else may load them in this file.

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/osd.dart' show OsdTextMeasurer;
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/player_controller.dart';
import 'package:skystream/features/player/application/panel_data.dart'
    show PlayerPanelTab;
import 'package:skystream/features/player/presentation/film_controls.dart';
import 'package:skystream/features/player/presentation/osd/osd_film.dart';
import 'package:skystream/features/player/presentation/osd/osd_focus.dart';
import 'package:skystream/features/player/data/player_platform_service.dart';
import 'package:skystream/features/player/presentation/view_models/player_dial.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/film_session.dart';
import '../../vlc_screen_harness.dart';
import '../../support/osd_corner.dart';

class _Window implements ControlsWindow {
  @override
  Future<void> openPanel(PlayerPanelTab tab) async {}
  @override
  bool get hasRoomBeside => false;
  @override
  Future<void> openParty() async {}
  @override
  Future<void> openDial(PlayerDial dial) async {}
  @override
  void leave() {}
}

void main() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  testWidgets('once it can draw, its subtitles keep clear of the bars and the '
      'keys reach every button', (tester) async {
    final it = FilmSession(
      PlayerFormFactor.desktop,
      capabilities: FakePlayerEngine.everything.copyWith(
        controlsDrawnByEngine: true,
        ownsWindow: true,
        pip: false,
      ),
    )..make();
    await it.play(tester);
    final osd = it.engine.osd!..resize(const Size(1440, 810));
    final focus = OsdFocus(direction: () => TextDirection.ltr);
    final l10n = lookupAppLocalizations(const Locale('en'));
    it.ui.chrome.poke();
    await tester.pump(const Duration(milliseconds: 400));
    it.engine.calls.clear();
    expect(OsdTextMeasurer.loaded, isNull);

    final film = FilmControls(
      session: it.session,
      controller: PlayerController(it.session),
      ui: it.ui,
      focus: focus,
      window: _Window(),
      l10n: l10n,
      playsNext: () => true,
      setRemaining: (_) {},
      systemVolume: () => it.volume,
      brightness: QuietBrightness(),
    );
    final drawn = OsdFilm(
      film,
      focus,
      osd: osd,
      window: it.engine.window,
      app: StandInApp(),
      words: (
        l10n: l10n,
        back: 'Back',
        direction: TextDirection.ltr,
        scaler: TextScaler.noScaling,
      ),
      moves: (_) => false,
    );
    expect(osd.layers, isEmpty);
    await tester.runAsync(OsdTextMeasurer.load);
    await tester.pump(const Duration(milliseconds: 40));
    expect(osd.layers, isNotEmpty);

    expect(double.parse(it.callsOf('insets').last), greaterThan(0.1));
    for (var i = 0; i < 3; i++) {
      osd.press('TAB');
      await tester.idle();
    }
    expect(focus.at, PlayerStop.playPause);

    drawn.dispose();
    film.dispose();
    focus.dispose();
    await it.dispose(tester);
  });
}
