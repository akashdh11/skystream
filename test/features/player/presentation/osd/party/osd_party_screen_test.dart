// The whole player with the film in mpv's own window: it hands that window the
// party there is, and opens the party's panel in it.

// These tests read the player's scoped providers from the scope the player's
// own widgets have, which is what the rule asks for.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async' show unawaited;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_mpv/osd.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/playback/window_party.dart';
import 'package:skystream/features/player/presentation/osd/osd_host.dart';
import 'package:skystream/features/player/presentation/osd/osd_player_view.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../../support/neutral_player_harness.dart';
import '../../../vlc_screen_harness.dart';
import 'stand_in_party.dart';

Future<(FakePlayerEngine, OsdPlayerViewState)> _open(
  WidgetTester tester,
  WindowParty? party,
) async {
  final engine = FakePlayerEngine(
    capabilities: FakePlayerEngine.everything.copyWith(
      controlsDrawnByEngine: true,
      ownsWindow: true,
      pip: false,
    ),
  );
  await pumpPlayerOn(
    tester,
    engine,
    pushed: true,
    isTv: false,
    window: const Size(1440, 810),
    overrides: [windowPartyProvider.overrideWithValue(party)],
  );
  await settle(tester);
  engine.osd!.resize(const Size(1440, 810));
  await firstFrame(tester, engine);
  await _rest(tester);
  return (engine, tester.state<OsdPlayerViewState>(find.byType(OsdPlayerView)));
}

Future<void> _rest(WidgetTester tester) =>
    tester.pump(const Duration(milliseconds: 400));

void main() {
  setUpAll(OsdTextMeasurer.load);
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  testWidgets('it shows the party there is, and opens its panel', (
    tester,
  ) async {
    final party = StandInParty.runs();
    addTearDown(party.dispose);
    final (engine, view) = await _open(tester, party);
    bool shows(OsdLayer layer) => engine.osd!.layers.containsKey(layer.index);

    party.seen = PartyGlimpse(chats: [said(1, 'Hello')]);
    await _rest(tester);
    expect(shows(OsdLayer.party), isTrue);

    var hasClosed = false;
    unawaited(view.openParty().then((_) => hasClosed = true));
    await _rest(tester);
    expect(shows(OsdLayer.partyPanel), isTrue);
    expect(shows(OsdLayer.party), isFalse);

    // What is copied, the film's own window says.
    engine.osd!
      ..press('UP')
      ..press('ENTER');
    await _rest(tester);
    engine.osd!.press('ENTER');
    await _rest(tester);
    expect(party.told, ['copy']);
    expect(view.debugToast?.message, AppLocalizationsEn().titleNameCopied);

    engine.osd!.press('ESC');
    await _rest(tester);
    expect(hasClosed, isTrue);
    expect(shows(OsdLayer.partyPanel), isFalse);

    await tester.pumpWidget(const SizedBox());
    expect(party.heardBy, 0);
  });

  testWidgets('and nothing where there is none', (tester) async {
    final (engine, view) = await _open(tester, null);
    await view.openParty();
    await _rest(tester);
    expect(engine.osd!.layers.keys, isNot(contains(OsdLayer.partyPanel.index)));
  });
}
