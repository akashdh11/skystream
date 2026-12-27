// What Back does once the current tab's own stack cannot pop (the shell's rungs
// of the Back ladder), on the real router and the real pages (pumpRouterApp).
//
// - The brief's tests, first: the TV ladder from the page to the exit (left to
//   right and right to left, with Reduce Motion on and off), the TV ladder from
//   an overlay to the exit, and system Back on the four Android presets.
// - On a TV: a default tab that has a stop, the ladder going by the tab and not
//   by the rail item that has focus, the park on the default tab's rail item
//   (focus never visits the page, not for a frame), the framework keeping Back,
//   and a keyboard's Back climbing the same ladder.
// - On an Android phone or tablet: what the framework tells the platform at each
//   root, a Default Home Screen tab that is not Home, and a default tab with a
//   page on it.
// - A keyboard's Back: it pops pages and switches no tab and leaves nothing.
//
// A test whose answer depends on the platform sets it (1E Ruling 50): the shell
// hands a Back to the system on Android alone, and the platform hears what the
// framework handles on Android alone.
//
// shell_back_controller_test.dart has the rest: the controller and the
// dispatcher on their own, and what the app's real pages cannot show yet over
// routers of its own, a mode at a tab root and a page that scrolls. A Default
// Home Screen setting that changes is there too: it needs a provider scope of
// its own, since the harness fixes the setting for the life of its scope.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show AppDestination;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, focusedStopId, press;
import 'package:skystream/app/shell/shell_back_controller.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';

import '../../support/library_page.dart';
import '../../support/pump_router_app.dart';
import '../../support/settings_stops.dart';

void main() {
  for (final reduceMotion in [false, true]) {
    for (final dir in TextDirection.values) {
      testWidgets(
        'TV, ${dir.name}${reduceMotion ? ', reduced motion' : ''}: content → the rail item without scrolling → the Default Home Screen tab → leave, no dialog',
        (tester) async {
          final app = await pumpRouterApp(
            tester,
            preset: FormFactorPreset.tv,
            location: '/settings',
            defaultHome: AppDestination.explore,
            textDirection: dir,
            reduceMotion: reduceMotion,
          );
          expectFocus(settingsFirstStop);
          await press(tester, 'B');
          expectFocus('rail.settings');
          expect((app.location, app.exits), ('/settings', 0));
          // the end direction goes back where Back came from
          await press(tester, dir == TextDirection.ltr ? 'R' : 'L');
          expectFocus(settingsFirstStop);
          await press(tester, 'BB');
          await tester.pumpAndSettle();
          expect((app.location, app.exits), ('/explore', 0));
          expectFocus('rail.explore');
          await press(tester, 'B');
          expect(app.exits, 1);
          expect(
            app.router.routerDelegate.navigatorKey.currentState!.canPop(),
            isFalse,
            reason: 'no confirmation route was pushed',
          );
        },
      );
    }
  }
  testWidgets(
    'the TV ladder from an overlay to the exit, one level per press',
    (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/settings',
      );
      await openDeveloperPage(tester);
      await press(tester, 'DO'); // Stream URL: the text-entry overlay
      await tester.pumpAndSettle();
      for (final (expected, location) in [
        ('settings-app-developer.play-address', besideTheList(developerPage)),
        (developerPageRow, besideTheList(developerPageParent)),
        ('settings-list.app', besideTheList(developerPageParent)),
        ('rail.settings', besideTheList(developerPageParent)),
        ('rail.home', '/home'),
      ]) {
        await press(tester, 'B');
        await tester.pumpAndSettle();
        expectFocus(expected);
        expect(('${app.router.state.uri}', app.exits), (location, 0));
      }
      await press(tester, 'B');
      expect(app.exits, 1);
    },
  );
  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.phoneLandscape,
    FormFactorPreset.tabletPortrait,
    FormFactorPreset.tabletLandscape,
  ]) {
    testWidgets(
      '${preset.name}: system Back goes to the default tab, then the system leaves with predictive back',
      (tester) async {
        final app = await pumpRouterApp(
          tester,
          preset: preset,
          location: settingsPage,
          overrides: [settingsInOnePane],
        );
        expect(app.frameworkHandlesBack, isTrue);
        await press(tester, 'B');
        await tester.pumpAndSettle();
        expect(app.location, '/settings');
        await press(tester, 'B');
        await tester.pumpAndSettle();
        expect((app.location, app.exits), ('/home', 0));
        expect(
          app.frameworkHandlesBack,
          isFalse,
          reason: 'Android may now animate back to home',
        );
        await press(tester, 'B');
        expect(app.exits, 1);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.android),
    );
  }

  group('on a TV', () {
    testWidgets('the default tab has a stop: content → its rail item → leave, '
        'and nothing switches', (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/settings',
        defaultHome: AppDestination.settings,
      );
      expectFocus(settingsFirstStop);
      await press(tester, 'B');
      expectFocus('rail.settings');
      expect((app.location, app.exits), ('/settings', 0));
      await press(tester, 'B');
      expect((app.location, app.exits), ('/settings', 1));
    });

    testWidgets('on the rail, Back goes to the default tab whichever item has '
        'focus: the ladder is the tab\'s', (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/settings',
      );
      await press(tester, 'L');
      await press(tester, 'U');
      expectFocus('rail.library');
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect((app.location, app.exits), ('/home', 0));
      expectFocus('rail.home');
    });

    testWidgets('the tab changes and focus parks on the default tab\'s item in '
        'one go: it never rests on the page that has a stop to enter, not for '
        'a frame', (tester) async {
      // Settings is the default tab and has a stop, which the first-focus rule
      // enters after every change of tab. The ladder's own park keeps the rail
      // item instead, and only because the park was asked in the same call as
      // the change: asked a frame later it comes after the frame that shows the
      // page, and the viewer sees the page's stop focused for that frame. The
      // app is on a tab with no stop, with focus on its item: every tab of the
      // app's starts on a stop of its own (plan 5A).
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/library',
        defaultHome: AppDestination.settings,
        overrides: [libraryWithoutStop()],
      );
      expectFocus('rail.library');
      // The pop, and then the frames that follow it, one at a time. (`press`
      // pumps two frames, which is more than the late park needs to hide in.)
      final seen = <String?>[focusedStopId()];
      await tester.binding.handlePopRoute();
      seen.add(focusedStopId());
      for (var frame = 1; frame <= 6; frame++) {
        await tester.pump(const Duration(milliseconds: 16));
        seen.add(focusedStopId());
      }
      expect(
        seen,
        everyElement(anyOf('rail.library', 'rail.settings')),
        reason: 'focus on every frame: $seen',
      );
      expect(seen.last, 'rail.settings');
      expect((app.location, app.exits), ('/settings', 0));
      await press(tester, 'R');
      expectFocus(settingsFirstStop);
    });

    testWidgets('the framework keeps Back, even at the default tab\'s root: a '
        'TV is never handed to the system\'s back-to-home', (tester) async {
      final app = await pumpRouterApp(tester, preset: FormFactorPreset.tv);
      expect(app.location, '/home');
      expect(app.frameworkHandlesBack, isTrue);
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('a keyboard\'s Back climbs the same ladder as the remote\'s', (
      tester,
    ) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/settings',
      );
      final back = app.container.read(backDispatcherProvider);
      expect(await back.keyboardBack(app.router), isTrue);
      await tester.pumpAndSettle();
      expectFocus('rail.settings');
      expect(await back.keyboardBack(app.router), isTrue);
      await tester.pumpAndSettle();
      expect((app.location, app.exits), ('/home', 0));
      expectFocus('rail.home');
      expect(await back.keyboardBack(app.router), isTrue);
      expect(app.exits, 1);
    });
  });

  group('on an Android phone or tablet', () {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tabletLandscape,
    ]) {
      testWidgets(
        '${preset.name}: the framework keeps Back at another tab\'s root and '
        'gives it to the system at the default tab\'s',
        (tester) async {
          final app = await pumpRouterApp(
            tester,
            preset: preset,
            location: settingsPage,
            overrides: [settingsInOnePane],
          );
          expect(app.frameworkHandlesBack, isTrue);
          await press(tester, 'B');
          await tester.pumpAndSettle();
          // The Settings tab's own root has nothing left to pop, so its navigator
          // reports that the framework needs no Back. The shell's PopScope keeps
          // the Back for the default tab, and the root navigator joins the two:
          // the platform hears true.
          expect((app.location, app.frameworkHandlesBack), ('/settings', true));
          final navigator = app.container.read(appNavigatorProvider);
          navigator.goTab(AppDestination.home);
          await tester.pumpAndSettle();
          expect((app.location, app.frameworkHandlesBack), ('/home', false));
          navigator.goTab(AppDestination.library);
          await tester.pumpAndSettle();
          expect((app.location, app.frameworkHandlesBack), ('/library', true));
        },
        variant: TargetPlatformVariant.only(TargetPlatform.android),
      );

      // Every other test here has Home as the default tab, so a Back that always
      // went to Home would pass them.
      testWidgets(
        '${preset.name}: Back goes to the Default Home Screen tab whichever it '
        'is, and there the system leaves',
        (tester) async {
          final app = await pumpRouterApp(
            tester,
            preset: preset,
            location: '/library',
            defaultHome: AppDestination.explore,
          );
          expect(app.frameworkHandlesBack, isTrue);
          await press(tester, 'B');
          await tester.pumpAndSettle();
          expect((app.location, app.exits), ('/explore', 0));
          expect(app.frameworkHandlesBack, isFalse);
          await press(tester, 'B');
          expect((app.location, app.exits), ('/explore', 1));
        },
        variant: TargetPlatformVariant.only(TargetPlatform.android),
      );
    }

    testWidgets('a default tab with a page: the page goes first, then the '
        'system leaves, and no tab switches', (tester) async {
      final app = await pumpRouterApp(
        tester,
        location: settingsPage,
        defaultHome: AppDestination.settings,
      );
      expect(app.frameworkHandlesBack, isTrue);
      await press(tester, 'B');
      await tester.pumpAndSettle();
      expect(
        (app.location, app.exits, app.frameworkHandlesBack),
        ('/settings', 0, false),
      );
      await press(tester, 'B');
      expect((app.location, app.exits), ('/settings', 1));
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));
  });

  group('a keyboard\'s Back', () {
    testWidgets('pops a page, then does nothing at the tab\'s root: it never '
        'switches the tab and never leaves', (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.desktop,
        location: settingsPage,
        overrides: [settingsInOnePane],
      );
      final back = app.container.read(backDispatcherProvider);
      expect(await back.keyboardBack(app.router), isTrue);
      await tester.pumpAndSettle();
      expect(app.location, '/settings');
      expect(await back.keyboardBack(app.router), isTrue);
      await tester.pumpAndSettle();
      expect((app.location, app.exits), ('/settings', 0));
    });

    testWidgets('at the default tab\'s root on Android nothing takes it, and '
        'the app stays: the system\'s Back would have left', (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tabletLandscape,
      );
      final back = app.container.read(backDispatcherProvider);
      expect(await back.keyboardBack(app.router), isFalse);
      await tester.pumpAndSettle();
      expect((app.location, app.exits), ('/home', 0));
    }, variant: TargetPlatformVariant.only(TargetPlatform.android));

    testWidgets('on a desktop OS the shell keeps it at the default tab\'s root '
        'too: there is no system Back to give it to', (tester) async {
      final app = await pumpRouterApp(tester, preset: FormFactorPreset.desktop);
      final back = app.container.read(backDispatcherProvider);
      expect(await back.keyboardBack(app.router), isTrue);
      await tester.pumpAndSettle();
      expect((app.location, app.exits), ('/home', 0));
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
  });
}
