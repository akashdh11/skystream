import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart' show focusedStopId;
import 'package:skystream/core/services/download_service.dart';
import 'package:skystream/features/player/presentation/input/player_input.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/player/presentation/screen/player_title_band.dart';
import 'package:skystream/features/player/presentation/view_models/player_metrics.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/features/player/presentation/view_models/startup_model.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

import 'support/engine_driver.dart';
import 'support/panel_finders.dart';
import 'support/player_finders.dart';
import 'vlc_screen_harness.dart';

/// Where the remote is while the card of the next episode is up, on the whole
/// screen. A card that asks something can only be answered with the focus in it:
/// anywhere else its countdown runs out behind blind presses of the D-pad.
void main() => onEveryEngine(_cases);

void _cases() {
  setUp(installEngineMocks);
  tearDown(removeEngineMocks);

  Future<AppLocalizations> english() =>
      AppLocalizations.delegate.load(const Locale('en'));

  final firstEpisode = Episode(
    name: 'Ep 01',
    url: 'https://example.com/e1.mp4',
    season: 1,
    episode: 1,
  );
  final nextEpisode = Episode(
    name: 'Ep 02',
    url: 'https://example.com/e2.mp4',
    season: 1,
    episode: 2,
    // A still, because the card is at its tallest with one and its height is
    // what the two clearance tests below are about - without one the card is
    // 38 dp shorter and would clear the top bar even with the clearance
    // deleted. It never resolves here (the binding answers every request with
    // a 400), so what renders is the card's own placeholder in a box that is
    // already laid out.
    posterUrl: 'https://example.com/e2.jpg',
    // Carried so the ten-foot geometry test can ask whether the card kept the
    // description, which is the first thing the phone layout drops.
    description: 'Buffy comes home to find her mother on the couch.',
  );

  /// A two-episode show that plays directly: `Remote` is the provider the
  /// resolver treats as already-playable, so no plugin is involved and the
  /// only thing this file has to stand up is playback itself.
  final show = MultimediaItem(
    title: 'Show',
    url: 'https://example.com/show',
    posterUrl: '',
    contentType: MultimediaContentType.series,
    episodes: [firstEpisode, nextEpisode],
    provider: 'Remote',
  );

  /// Drives the first episode to ten seconds from its end, which is inside the
  /// screen's 15-second lead-in and is what raises the card.
  ///
  /// Hands back a peek at the download service, which is the advance's own
  /// tell: the disk lookup is the first await of `_advance` and the service is
  /// built lazily the first time that runs, so null means no advance was ever
  /// started, and non-null means one started and is parked on the shut gate.
  Future<GatedDownloads? Function()> pumpToCredits(WidgetTester tester) async {
    GatedDownloads? downloads;
    await pumpPlayer(
      tester,
      item: show,
      episode: firstEpisode,
      videoUrl: firstEpisode.url,
      overrides: [
        downloadServiceProvider.overrideWith(
          (ref) => downloads = GatedDownloads(ref),
        ),
      ],
    );
    await sendFirstFrame(tester);
    // Before that a key would still be meant for the start-up view.
    await tester.pump(StartupModel.settles);
    await revealPlayerControls(tester);
    await sendEvent(tester, snapshot(position: 1190000, duration: 1200000));
    await tester.pump();
    return () => downloads;
  }

  /// The half of a remote's Back that is a key. The player leaves it alone, and
  /// answers the `popRoute` that Android sends after it.
  Future<void> sendBackKey(WidgetTester tester) => tester.sendKeyEvent(
    LogicalKeyboardKey.goBack,
    platform: 'android',
    physicalKey: PhysicalKeyboardKey.escape,
  );

  /// A game controller's Select. Android is the only platform whose tables
  /// carry BUTTON_A, and it is the platform that matters: a Shield remote, an
  /// Xbox or PlayStation pad, and any Android TV device reporting DPAD_CENTER
  /// as BUTTON_A all arrive here.
  Future<void> sendGameButtonA(WidgetTester tester) => tester.sendKeyEvent(
    LogicalKeyboardKey.gameButtonA,
    platform: 'android',
    physicalKey: PhysicalKeyboardKey.gameButtonA,
  );

  group('the up-next card on a television', () {
    testWidgets('takes the remote when it appears', variant: texturePlatform, (
      tester,
    ) async {
      await pumpToCredits(tester);
      final l10n = await english();

      expect(find.text(l10n.playNow), findsOneWidget);
      expect(
        filmControls(tester).focus.at,
        PlayerStop.playNext,
        reason: 'the card must own the remote, or the auto-advance is blind',
      );

      await tester.pumpWidget(const SizedBox());
    });

    testWidgets(
      'Back with the card up cancels it and the player stays',
      variant: texturePlatform,
      (tester) async {
        await pumpToCredits(tester);
        final l10n = await english();
        expect(find.text(l10n.playNow), findsOneWidget);

        // Before that it would still be meant for the film.
        await tester.pump(PlayerInput.chipSettles);

        // One press, as a remote delivers it.
        await sendBackKey(tester);
        await sendBack(tester);
        await tester.pump();

        expect(
          find.text(l10n.playNow),
          findsNothing,
          reason: 'Back inside the card means "no", not "hide the bars"',
        );
        expect(
          find.byKey(PlayerKeys.controls),
          findsOneWidget,
          reason: 'declining the advance must not leave the player',
        );
        expect(find.byType(PlayerScreen), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'Cancel answers a game controller A',
      variant: texturePlatform,
      (tester) async {
        final downloads = await pumpToCredits(tester);
        final l10n = await english();

        // Before that it would still be meant for the film.
        await tester.pump(PlayerInput.chipSettles);

        // Down off Play now, the card's other control: the two actions are
        // stacked so each of them can hold a label the row clipped.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(filmControls(tester).focus.at, PlayerStop.notNext);

        final lookups = downloads()?.lookups;
        await sendGameButtonA(tester);
        await tester.pump();

        expect(find.text(l10n.playNow), findsNothing);
        expect(find.byKey(PlayerKeys.controls), findsOneWidget);
        expect(
          downloads()?.lookups,
          lookups,
          reason: 'Cancel must not start an advance',
        );

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'Play now answers a game controller A',
      variant: texturePlatform,
      (tester) async {
        final downloads = await pumpToCredits(tester);
        final l10n = await english();
        expect(filmControls(tester).focus.at, PlayerStop.playNext);
        // Before that it would still be meant for the film.
        await tester.pump(PlayerInput.chipSettles);

        final lookups = downloads()?.lookups ?? 0;
        await sendGameButtonA(tester);
        await tester.pump();

        expect(
          find.text(l10n.playNow),
          findsNothing,
          reason: 'A on Play now takes the advance, exactly as Select does',
        );
        // The advance really started and is parked on the gated disk lookup,
        // rather than the card merely having been dismissed.
        expect(
          downloads()?.lookups,
          lookups + 1,
          reason: 'A on Play now must start the advance',
        );
        expect(find.byType(PlayerScreen), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
      },
    );
  });

  group('the up-next card behind an open panel', () {
    /// Whether whatever holds focus is inside the panel, as
    /// screen_panel_test.dart asks it.
    bool focusInPanel() => focusedWithin(PlayerKeys.panel) != null;

    testWidgets(
      'leaves the remote in the panel, and takes it when the panel closes',
      variant: texturePlatform,
      (tester) async {
        await pumpPlayer(
          tester,
          item: show,
          episode: firstEpisode,
          videoUrl: firstEpisode.url,
        );
        await sendFirstFrame(tester);
        // Forty seconds out: outside the screen's 15 s lead-in, so the card is
        // not up yet and the panel opens over a bare player.
        await sendEvent(tester, snapshot(position: 1160000, duration: 1200000));
        await tester.pump();
        expect(find.byKey(PlayerKeys.upNextCard), findsNothing);

        await revealPlayerControls(tester);
        await tester.tap(playerButton(PlayerStop.options));
        await settle(tester);
        // As a remote goes: up to the tabs, along them, and down into the list.
        const strip = 'player.panel.tabs.';
        for (var i = 0; focusedStopId() != '${strip}episodes'; i++) {
          expect(i, lessThan(8), reason: 'the tab is within reach');
          await tester.sendKeyEvent(
            focusedStopId()!.startsWith(strip)
                ? LogicalKeyboardKey.arrowRight
                : LogicalKeyboardKey.arrowUp,
          );
          await settle(tester);
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await settle(tester);
        expect(find.byKey(PlayerKeys.panel), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await settle(tester);
        expect(focusedPanelRow(), contains('Episode 1'), reason: 'it plays');
        final inPanel = FocusManager.instance.primaryFocus;

        // Now cross into the lead-in with the panel still up.
        await sendEvent(tester, snapshot(position: 1190000, duration: 1200000));
        await tester.pump();
        expect(
          find.byKey(PlayerKeys.upNextCard),
          findsNothing,
          reason: 'nobody is asked what they can not see',
        );
        expect(find.byKey(PlayerKeys.panel), findsOneWidget);
        expect(
          focusInPanel(),
          isTrue,
          reason:
              'an offer that falls due under a modal must not take the remote '
              'out of it: the viewer is looking at the panel',
        );
        expect(FocusManager.instance.primaryFocus, same(inPanel));

        // And the D-pad still walks the panel rather than a control hidden
        // under the barrier.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        expect(focusInPanel(), isTrue);
        expect(
          FocusManager.instance.primaryFocus,
          isNot(same(inPanel)),
          reason: 'the panel is still navigable',
        );
        expect(focusedPanelRow(), contains('Episode 2'));

        // Closing the panel is what hands the remote to the waiting card.
        await sendBack(tester);
        await settle(tester);
        expect(find.byKey(PlayerKeys.panel), findsNothing);
        expect(find.byKey(PlayerKeys.upNextCard), findsOneWidget);
        expect(
          filmControls(tester).focus.at,
          PlayerStop.playNext,
          reason:
              'the offer waited for the panel to close, and must take the '
              'remote the moment that is out of the way',
        );

        await tester.pumpWidget(const SizedBox());
      },
    );
  });

  // How wide it is, and where it stands in every window, is in
  // player_prompts_view_test.dart: here with the screen's own bars round it.
  testWidgets(
    'the up-next card on a 960x540 television leaves the bars free',
    variant: texturePlatform,
    (tester) async {
      await pumpToCredits(tester);
      final card = tester.getRect(find.byKey(PlayerKeys.upNextCard));
      const metrics = PlayerMetrics(
        device: DeviceClass.tv,
        window: Size(960, 540),
      );
      expect(card.width, metrics.nextWidth);
      expect(card.right, 960 - metrics.side);
      expect(card.overlaps(metrics.titleBand), isFalse);
      expect(
        card.overlaps(tester.getRect(find.byKey(PlayerKeys.seekBar))),
        isFalse,
      );
      expect(
        card.overlaps(tester.getRect(playerButton(PlayerStop.options))),
        isFalse,
      );
      expect(
        card.overlaps(
          tester.getRect(
            find.descendant(
              of: find.byType(PlayerTitleBand),
              matching: find.textContaining('Show'),
            ),
          ),
        ),
        isFalse,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
}
