// The player over the shell (task 1E-13): the pieces of 1E put together as 1G
// will compose them, on a TV, a phone and a desktop. The player is opened from
// the developer page and closed again, while the toast host stands down over it
// and shows toasts again after it, focus returns to the opener on a TV, the
// app's highlight strategy is restored, and the desktop title bar is gone while
// the player is up. A toast whose run ends while the player is up is gone when
// it closes, and the developer page opens no second player.
import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart'
    show LogicalKeyboardKey, PhysicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfInteractive, NfToast, NfToasts;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/router/routes.dart' show kPlayerPath;
import 'package:skystream/app/router/settings_location.dart'
    show settingsPlaceIn;
import 'package:skystream/app/shell/desktop_title_bar.dart'
    show DesktopTitleBar;
import 'package:skystream/common/desktop/window_strip.dart';
import 'package:skystream/features/developer/developer.dart'
    show DevDisplayReadout, PickedDevFile, devFilePickerProvider;

import '../../features/developer/support/fakes.dart' show FakePicker;
import '../../support/player_probe.dart' show PlayerProbe;
import '../../support/pump_router_app.dart';

/// How long every toast in this file runs. Each toast is given it, though it is
/// also the kit's default for an info toast, so that a change of that default
/// cannot change what the pumps below wait for.
const Duration _toastRun = Duration(seconds: 3);

/// The file the picker answers with, whose path the player is given.
const PickedDevFile _pickedFile = PickedDevFile(
  name: 'a.mp4',
  path: '/d/a.mp4',
);

/// A picker that answers [_pickedFile].
FakePicker _picker() => FakePicker(_pickedFile);

/// The three layouts the player is tried on.
const List<FormFactorPreset> _presets = [
  FormFactorPreset.tv,
  FormFactorPreset.phonePortrait,
  FormFactorPreset.desktop,
];

/// Starts the app on the developer page as [preset] and opens the player from
/// its "Play local video file" row, as a person does: with OK on a TV, with a
/// tap elsewhere. The picker answers a file called `a.mp4`. Returns the harness,
/// with the player on top.
Future<RouterHarness> _openPlayerFromTheDeveloperPage(
  WidgetTester tester,
  FormFactorPreset preset,
) async {
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    location: '/settings/app/developer',
    overrides: [devFilePickerProvider.overrideWithValue(_picker())],
  );
  if (preset.isTv) {
    // From its section into the page, on its first row.
    await press(tester, 'RO');
  } else {
    await tester.tap(
      find.ancestor(
        of: find.text('Play local video file'),
        matching: find.byType(NfInteractive),
      ),
    );
  }
  await tester.pumpAndSettle();
  expect(app.location, kPlayerPath, reason: preset.name);
  return app;
}

/// Whether [app] is on the developer page, whichever way its location spells it:
/// on a TV and a computer the page stands beside Settings' list.
void _expectTheDeveloperPage(RouterHarness app, {String? reason}) => expect(
  '${settingsPlaceIn(app.router.state.uri)}',
  'app/developer',
  reason: reason,
);

/// Runs [body] on the platform [preset] belongs to (1E Ruling 50), for a test
/// that tries several presets and so cannot have a `TargetPlatformVariant` for
/// each. The platform is put back as [body] ends: the binding checks that no
/// debug variable is left set before any tear-down runs.
Future<void> _onPlatformOf(
  FormFactorPreset preset,
  Future<void> Function() body,
) async {
  debugDefaultTargetPlatformOverride = preset.targetPlatform;
  try {
    await body();
  } finally {
    debugDefaultTargetPlatformOverride = null;
  }
}

void main() {
  for (final preset in _presets) {
    testWidgets(
      '${preset.name}: from the developer page to the player and back to the opener',
      (tester) async {
        final app = await _openPlayerFromTheDeveloperPage(tester, preset);
        expect(
          tester.widget<PlayerProbe>(find.byType(PlayerProbe)).launch.videoUrl,
          _pickedFile.path,
        );
        // Focus has left the opener for the player, so that its return, below,
        // is a return.
        if (preset.isTv) expectFocus('player-probe');
        NfToasts.of(tester.element(find.byType(PlayerProbe)))
            .show(const NfToast('Updated 3 extensions', duration: _toastRun));
        await tester.pump();
        expect(
          find.text('Updated 3 extensions'),
          findsNothing,
          reason: 'the toast host stands down over the player',
        );
        await press(tester, 'B');
        await tester.pumpAndSettle();
        _expectTheDeveloperPage(app);
        // The player closed a moment after the first toast was raised, so that
        // toast is up on the page now, with most of its run left. Toasts queue
        // one at a time: its run ends here, or the next would wait behind it.
        await tester.pump(_toastRun);
        await tester.pumpAndSettle();
        NfToasts.of(tester.element(find.byType(DevDisplayReadout)))
            .show(const NfToast('Back on the page', duration: _toastRun));
        await tester.pump();
        expect(
          find.text('Back on the page'),
          findsOneWidget,
          reason: 'the host shows toasts again',
        );
        if (preset.isTv) expectFocus('settings-app-developer.play-file');
        expect(
          FocusManager.instance.highlightStrategy,
          preset.isTv
              ? FocusHighlightStrategy.alwaysTraditional
              : FocusHighlightStrategy.alwaysTouch,
          reason: "the player host hands the app's highlight strategy back",
        );
      },
      // The preset's own platform (1E Ruling 50): android for the TV and the
      // phone, linux for the desktop, where the title bar is over the app.
      variant: TargetPlatformVariant.only(preset.targetPlatform),
    );
  }

  // One test for the three presets, each on its own platform as in the flows
  // above. A toast raised over the player is not held back with its clock
  // stopped, nor started afresh when the player closes: its clock goes on
  // while the host stands down, so one whose run is over is gone with the
  // player. The flows above cannot see it, since the player closes in them
  // while the first toast has most of its run left.
  testWidgets(
    'a toast whose run ends while the player is up is gone after it closes',
    (tester) async {
      for (final preset in _presets) {
        await _onPlatformOf(preset, () async {
          final app = await _openPlayerFromTheDeveloperPage(tester, preset);
          NfToasts.of(tester.element(find.byType(PlayerProbe)))
              .show(const NfToast('Updated 3 extensions', duration: _toastRun));
          await tester.pump();
          expect(
            find.text('Updated 3 extensions'),
            findsNothing,
            reason: '${preset.name}: raised over the player, so not drawn',
          );
          // Past its run, with the player still up. Twice the run, so that it
          // is past it whenever the clock was started.
          await tester.pump(_toastRun * 2);
          await tester.pumpAndSettle();
          expect(
            app.location,
            kPlayerPath,
            reason: '${preset.name}: the player was up all the while',
          );
          await press(tester, 'B');
          // The player is closed and the host shows toasts again, so a toast
          // that was held back for it would be on screen by now.
          _expectTheDeveloperPage(
            app,
            reason: '${preset.name}: the player is closed',
          );
          expect(
            find.text('Updated 3 extensions'),
            findsNothing,
            reason: '${preset.name}: gone right after Back',
          );
          await tester.pumpAndSettle();
          expect(
            find.text('Updated 3 extensions'),
            findsNothing,
            reason: '${preset.name}: and gone when the page has settled',
          );
          NfToasts.of(tester.element(find.byType(DevDisplayReadout)))
              .show(const NfToast('Back on the page', duration: _toastRun));
          await tester.pump();
          expect(
            find.text('Back on the page'),
            findsOneWidget,
            reason: '${preset.name}: the next toast shows at once',
          );
        });
      }
    },
  );

  // The developer page opens no player while one is up (1E Rulings 46 and 61):
  // a second player is a second engine. OK pressed twice before the player has
  // taken focus, as a remote's quick presses come with no frame between them,
  // reaches the page's row twice. The player is on top at the second press,
  // though not yet drawn, and the row is still at the first one: one player, one
  // file asked for. That the controller refuses a second request too, and logs
  // it, is dev_play_controller_test.dart's.
  testWidgets('TV: OK pressed twice on the developer page opens one player', (
    tester,
  ) async {
    final picker = _picker();
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.tv,
      location: '/settings/app/developer',
      overrides: [devFilePickerProvider.overrideWithValue(picker)],
    );
    await press(tester, 'R');
    expectFocus('settings-app-developer.play-file');
    Future<void> ok() => tester.sendKeyEvent(
      LogicalKeyboardKey.select,
      platform: 'android',
      physicalKey: PhysicalKeyboardKey.enter,
    );
    await ok();
    expect(app.location, kPlayerPath);
    expect(app.container.read(playerOnTopProvider).value, isTrue);
    expectFocus('settings-app-developer.play-file');
    await ok();
    await tester.pumpAndSettle();
    expect(find.byType(PlayerProbe, skipOffstage: false), findsOneWidget);
    expect(picker.asked, [true], reason: 'the second press asked for nothing');
    await press(tester, 'B');
    await tester.pumpAndSettle();
    _expectTheDeveloperPage(app);
  });

  // What shows of the player in the app's window is the screen while a film loads,
  // and that has the window's buttons as every page does (the owner, 29 December
  // 2026).
  testWidgets(
    "on a computer the window's buttons stay as the player opens, and it keeps "
    'clear of them as every page does',
    (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.desktop,
        location: '/settings/app/developer',
        overrides: [devFilePickerProvider.overrideWithValue(_picker())],
      );
      final close = find.byKey(DesktopTitleBar.keyOf(WindowButton.close));
      final place = tester.getRect(close);
      await tester.tap(
        find.ancestor(
          of: find.text('Play local video file'),
          matching: find.byType(NfInteractive),
        ),
      );
      await tester.pumpAndSettle();
      expect(app.location, kPlayerPath);
      expect(tester.getRect(close), place);
      expect(
        MediaQuery.viewPaddingOf(tester.element(find.byType(PlayerProbe))).top,
        WindowStrip.here!.height,
      );
      await press(tester, 'B');
      await tester.pumpAndSettle();
      _expectTheDeveloperPage(app);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.windows,
      TargetPlatform.linux,
    }),
  );
}
