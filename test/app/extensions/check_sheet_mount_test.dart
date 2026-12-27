// The mount of the sheet that shows a site's check to a person: on the root
// navigator, over the player too, in the shape of the device; and when it says
// that the person has the app before them, so that one may open by itself.
//
// The app is its real router (`pumpRouterApp`), whose player is the stand-in
// `PlayerProbe`. That start-up hands the mount over is check_sheet_start_test's.
import 'dart:async';

import 'package:challenge_browser/challenge_browser.dart';
import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show BottomSheet, Dialog;
import 'package:sky_core/sky_core.dart' show MultimediaItem, PlayerLaunch;
import 'package:sky_player_platform_interface/testing.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/app/extensions/check_sheet_mount.dart';
import 'package:skystream/app/router/routes.dart' show kPlayerPath;
import 'package:skystream/common/navigation/app_navigator_provider.dart'
    show appNavigatorProvider;
import 'package:skystream/common/navigation/root_navigator_key.dart';
import 'package:skystream/features/player/application/film_window.dart';

import '../../features/extensions/support/cloudstream_page_fakes.dart'
    show answerChallengeHost, recordPlatformViews;
import '../../support/pump_router_app.dart';

const _strings = ChallengeSheetStrings(
  note: 'a site checks',
  retry: 'Retry',
  fullScreen: 'Full screen',
  exitFullScreen: 'Exit full screen',
  close: 'Close',
  done: 'Done',
  verified: 'Verified',
);

CheckSheetMount _mount({
  BuildContext? Function()? context,
  ValueListenable<bool>? foreground,
  FilmWindow? film,
  ValueListenable<bool>? smallWindow,
}) => CheckSheetMount(
  context: context ?? () => rootNavigatorKey.currentContext,
  foreground: foreground ?? ValueNotifier(true),
  film: () => film,
  smallWindow: smallWindow ?? ValueNotifier(false),
);

/// Who minds the app's window beside the film's, as a test says.
final class _Keeper extends Fake implements FilmWindowKeeper {
  @override
  final ValueNotifier<bool> isAppAway = ValueNotifier(false);

  @override
  Future<bool> begin({String? title}) async => true;

  @override
  Future<void> leave() async {}
}

/// Runs half a second of frames: the sheet's entrance or exit, and the focus it
/// hands back after.
Future<void> _run(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  group('the app is before the person', () {
    test('while it is in front, and not while it is behind another one or is '
        'the small window itself', () {
      final foreground = ValueNotifier(true);
      final small = ValueNotifier(false);
      final mount = _mount(foreground: foreground, smallWindow: small);
      expect(mount.appSeen(), isTrue);
      small.value = true;
      expect(mount.appSeen(), isFalse);
      small.value = false;
      foreground.value = false;
      expect(mount.appSeen(), isFalse);
      foreground.value = true;
      expect(mount.appSeen(), isTrue);
    });

    testWidgets('beside a film in a window of its own until that is up, and '
        "again once the app's is back: the app counts as in front meanwhile", (
      tester,
    ) async {
      final engine = FakePlayerEngine(
        capabilities: FakePlayerEngine.everything.copyWith(
          ownsWindow: true,
          controlsDrawnByEngine: true,
        ),
      );
      final keeper = _Keeper();
      final film = FilmWindow(engine)..keeper = keeper;
      final mount = _mount(film: film);
      await film.begin();
      expect(mount.appSeen(), isTrue, reason: 'nothing of the film yet');
      engine.becomeReady(duration: const Duration(minutes: 1));
      await tester.pump();
      expect(film.isInFront, isTrue);
      expect(mount.appSeen(), isFalse, reason: 'the film stands over the app');
      keeper.isAppAway.value = true;
      expect(mount.appSeen(), isFalse);
      await film.leave();
      expect(film.isInFront, isFalse);
      expect(mount.appSeen(), isFalse, reason: "the app's is still hidden");
      keeper.isAppAway.value = false;
      expect(mount.appSeen(), isTrue);
    });
  });

  for (final (preset, shape) in [
    (FormFactorPreset.phonePortrait, BottomSheet),
    (FormFactorPreset.phoneLandscape, BottomSheet),
    (FormFactorPreset.tabletLandscape, Dialog),
    (FormFactorPreset.desktop, Dialog),
    (FormFactorPreset.tv, Dialog),
  ]) {
    testWidgets('${preset.name}: it shows over the player, and Back closes it '
        'and not the player', (tester) async {
      answerChallengeHost();
      recordPlatformViews(tester);
      final browser = await ChallengeBrowser.create();
      final app = await pumpRouterApp(tester, preset: preset);
      unawaited(
        app.container
            .read(appNavigatorProvider)
            .openPlayer(
              PlayerLaunch(
                item: MultimediaItem(title: 't', url: 'u', posterUrl: ''),
                videoUrl: 'u',
              ),
            ),
      );
      await tester.pumpAndSettle();
      if (preset.isTv) expectFocus('player-probe');

      ChallengeSheetResult? left;
      unawaited(
        _mount()
            .show(
              browser: browser,
              strings: _strings,
              cleared: Completer<void>().future,
            )
            .then((how) => left = how),
      );
      await _run(tester);
      expect(find.byType(shape), findsOneWidget);
      expect(find.text('a site checks').hitTestable(), findsOneWidget);
      final page = tester.getSize(find.byType(ChallengeBrowserView));
      if (preset.isTv) {
        expect(page.width, greaterThan(900), reason: 'all of it');
      }
      expect(page.height, greaterThan(150), reason: 'room for a check');

      await press(tester, 'B');
      await _run(tester);
      expect(left, ChallengeSheetResult.closed);
      expect(find.byType(ChallengeBrowserView), findsNothing);
      expect(app.location, kPlayerPath);
      if (preset.isTv) expectFocus('player-probe');
    });
  }

  testWidgets("a sheet that is up as the app's screens go fails, for nothing "
      'would answer it', (tester) async {
    answerChallengeHost();
    recordPlatformViews(tester);
    final browser = await ChallengeBrowser.create();
    await pumpRouterApp(tester, preset: FormFactorPreset.phonePortrait);
    final mount = _mount();
    Object? failure;
    unawaited(
      mount
          .show(
            browser: browser,
            strings: _strings,
            cleared: Completer<void>().future,
          )
          .then((_) {}, onError: (Object error) => failure = error),
    );
    await _run(tester);
    expect(find.byType(ChallengeBrowserView), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(failure, isNull, reason: 'the route itself says nothing');
    mount.end();
    await tester.pump();
    expect(failure, isStateError);
  });

  testWidgets('with no screen to show it on it fails, and does not count as '
      'closed by the person', (tester) async {
    answerChallengeHost();
    final browser = await ChallengeBrowser.create();
    await expectLater(
      _mount(context: () => null).show(
        browser: browser,
        strings: _strings,
        cleared: Completer<void>().future,
      ),
      throwsStateError,
    );
  });
}
