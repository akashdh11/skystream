// Esc, Alt+← and the mouse's back button (task 1E-11): they pop overlays and
// pages and never switch a tab or leave the app, on a TV they follow the
// remote's Back ladder, and the keys stand down while the player is on top.
// Alt+← stays with a text field that has focus. Esc first offers DismissIntent
// to the control that has focus (Ruling 51), and the mouse's button acts on a
// desktop only (Ruling 52), so every step of it runs under a desktop platform
// (Ruling 50).
import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/gestures.dart'
    show
        PointerDeviceKind,
        kBackMouseButton,
        kForwardMouseButton,
        kMiddleMouseButton,
        kPrimaryMouseButton,
        kSecondaryMouseButton;
import 'package:material_ui/material_ui.dart'
    show
        Autocomplete,
        DropdownMenu,
        DropdownMenuEntry,
        MaterialApp,
        MaterialPageRoute,
        MenuAnchor,
        MenuItemButton,
        Scaffold,
        SelectionArea,
        TextButton,
        showDialog,
        TextField,
        Tooltip,
        TooltipState;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart' show GoRoute, GoRouter;
import 'package:nightfall/nightfall.dart'
    show NfInteractionKind, NfInteractive, NfTvRail;
import 'package:sky_core/sky_core.dart' show MultimediaItem, PlayerLaunch;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press, pumpNf;
import 'package:skystream/app/router/app_router.dart' show appRouterProvider;
import 'package:skystream/app/router/player_on_top.dart';
import 'package:skystream/app/router/routes.dart' show kPlayerPath;
import 'package:skystream/app/shell/back_on_dismiss.dart';
import 'package:skystream/app/shell/back_shortcuts.dart';
import 'package:skystream/app/shell/shell_back_controller.dart'
    show BackDispatcher, backDispatcherProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/settings/settings.dart' show SettingsScreen;

import '../../support/player_probe.dart' show PlayerProbe;
import '../../support/pump_router_app.dart';
import '../../support/settings_stops.dart';

Future<void> _esc(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.escape);
  await tester.pumpAndSettle();
}

Future<void> _altLeft(WidgetTester tester) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
  await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
  await tester.pumpAndSettle();
}

Future<void> _mouseBack(
  WidgetTester tester, [
  Offset at = const Offset(400, 400),
]) async {
  final mouse = await tester.createGesture(
    kind: PointerDeviceKind.mouse,
    buttons: kBackMouseButton,
  );
  addTearDown(mouse.removePointer);
  await mouse.down(at);
  await mouse.up();
  await tester.pumpAndSettle();
}

/// Presses and lets go of [key] with each of [modifiers] held down.
Future<void> _chord(
  WidgetTester tester,
  List<LogicalKeyboardKey> modifiers,
  LogicalKeyboardKey key,
) async {
  for (final modifier in modifiers) {
    await tester.sendKeyDownEvent(modifier);
  }
  await tester.sendKeyEvent(key);
  for (final modifier in modifiers.reversed) {
    await tester.sendKeyUpEvent(modifier);
  }
  await tester.pumpAndSettle();
}

/// Opens the developer page's link entry, an overlay with a text field in it,
/// by tapping the row. It is the row and not its label: the ink sits above the
/// text.
Future<void> _openLinkEntry(WidgetTester tester) async {
  await tester.tap(
    find.ancestor(
      of: find.text('Stream URL'),
      matching: find.byType(NfInteractive),
    ),
  );
  await tester.pumpAndSettle();
}

PlayerLaunch _launch() => PlayerLaunch(
  item: MultimediaItem(title: 't', url: 'u', posterUrl: ''),
  videoUrl: 'u',
);

/// A dispatcher that pops nothing and keeps the routers it was asked to pop.
class _RecordingDispatcher extends BackDispatcher {
  final List<GoRouter> asked = [];

  @override
  Future<bool> keyboardBack(GoRouter router, {bool byEsc = false}) async {
    asked.add(router);
    return true;
  }
}

/// The app on a [_RecordingDispatcher], so a test sees whether Esc was taken as
/// a Back (the dispatcher was asked, and nothing popped) or went on to
/// something else (it was not asked).
Future<(RouterHarness, _RecordingDispatcher)> _pumpRecording(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.desktop,
  String? location,
}) async {
  final dispatcher = _RecordingDispatcher();
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    location: location,
    overrides: [
      backDispatcherProvider.overrideWithValue(dispatcher),
      settingsInOnePane,
    ],
  );
  return (app, dispatcher);
}

/// Pushes [page] over the app on the root navigator, in a plain
/// `MaterialPageRoute` that the router does not know. A page route's own
/// dismiss action is disabled, so on a page there is nothing for Esc to dismiss
/// unless the page brings something.
Future<void> _pushPage(
  WidgetTester tester,
  RouterHarness app,
  Widget page,
) async {
  unawaited(
    app.router.routerDelegate.navigatorKey.currentState!.push<void>(
      MaterialPageRoute<void>(builder: (_) => Scaffold(body: page)),
    ),
  );
  await tester.pumpAndSettle();
}

/// Pushes [content] as a page of the router, as `NfRoutePage` builds one: under
/// the page's own answer to the dismiss key (1E Ruling 54).
Future<void> _pushRoutePage(
  WidgetTester tester,
  RouterHarness app,
  Widget content,
) => _pushPage(tester, app, BackOnDismiss(child: content));

/// A control that takes focus as its page opens and whose tooltip is [name],
/// as an icon button's is: keyboard focus shows it at once. The box under it
/// is keyed [name] too.
Widget _tooltipped(String name) => Center(
  child: NfInteractive(
    kind: NfInteractionKind.control,
    autofocus: true,
    onTap: () {},
    tooltip: name,
    semanticLabel: name,
    builder: (context, state) =>
        SizedBox(key: Key(name), width: 48, height: 48),
  ),
);

/// A `DismissIntent` action that is never enabled, and counts the times it is
/// invoked all the same.
class _NeverDismiss extends DismissAction {
  int invoked = 0;

  @override
  bool isEnabled(DismissIntent intent) => false;

  @override
  Object? invoke(DismissIntent intent) {
    invoked++;
    return null;
  }
}

void main() {
  for (final preset in [
    FormFactorPreset.desktop,
    FormFactorPreset.desktopNarrow,
    FormFactorPreset.tabletLandscape,
  ]) {
    testWidgets(
      preset.isDesktopOs
          ? '${preset.name}: Esc, Alt+← and the mouse back button pop a page and never leave a tab'
          : '${preset.name}: Esc and Alt+← pop a page and never leave a tab, and the mouse back button is left to the system',
      (tester) async {
        final app = await pumpRouterApp(
          tester,
          preset: preset,
          overrides: [settingsInOnePane],
        );
        for (final back in [_esc, _altLeft, _mouseBack]) {
          // On Android the system turns the button into its own Back, and the
          // app does nothing (1E Ruling 52).
          final left = back == _mouseBack && !preset.isDesktopOs;
          final popped = left ? settingsPage : '/settings';
          app.router.go(settingsPage);
          await tester.pumpAndSettle();
          await back(tester);
          expect(app.location, popped);
          await back(tester);
          expect((app.location, app.exits), (popped, 0));
        }
      },
      // The preset's own platform, set by the test (1E Ruling 50).
      variant: TargetPlatformVariant.only(preset.targetPlatform),
    );
  }
  testWidgets(
    'in a text field Alt+← stays with the field and Esc closes its overlay',
    (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.desktop,
        location: developerPage,
        overrides: [settingsInOnePane],
      );
      await _openLinkEntry(tester);
      await tester.enterText(find.byType(EditableText), 'http://host/a b');
      await _altLeft(tester);
      expect(find.byType(EditableText), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        (find.byType(EditableText).evaluate().isEmpty, app.location),
        (true, developerPage),
      );
    },
  );
  testWidgets(
    'with the player on top, the keys stay with it, and the mouse back button '
    'closes what is over it and then leaves it',
    (tester) async {
      final app = await pumpRouterApp(tester, preset: FormFactorPreset.desktop);
      unawaited(app.container.read(appNavigatorProvider).openPlayer(_launch()));
      await tester.pumpAndSettle();
      expect(app.container.read(playerOnTopProvider).value, isTrue);
      await _esc(tester);
      await _altLeft(tester);
      expect(app.location, kPlayerPath);
      // A panel of the player's is a route that the router doesn't know.
      unawaited(
        showDialog<void>(
          context: tester.element(find.byType(PlayerProbe)),
          builder: (_) => const Text('panel'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('panel'), findsOneWidget);
      await _mouseBack(tester);
      expect(
        (find.text('panel').evaluate().isEmpty, app.location),
        (true, kPlayerPath),
      );
      // One that has a page of its own open goes back in it first. That is all
      // the press does, though it is let go of beside the panel.
      var pagesBack = 0;
      unawaited(
        showDialog<void>(
          context: tester.element(find.byType(PlayerProbe)),
          builder: (_) => PopScope(
            canPop: false,
            onPopInvokedWithResult: (popped, _) => popped ? null : pagesBack++,
            child: const Center(child: Text('page')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await _mouseBack(tester, const Offset(5, 5));
      expect((pagesBack, app.location), (1, kPlayerPath));
      expect(find.text('page'), findsOneWidget);
      Navigator.of(tester.element(find.text('page'))).pop();
      await tester.pumpAndSettle();
      await _mouseBack(tester);
      expect(app.location, isNot(kPlayerPath));
    },
    // The mouse's button is the app's on a desktop only.
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );
  // A window that leaves full screen under a held button may not hear that it was
  // let go of (macOS), and then takes no other press.
  testWidgets('the mouse back button goes back as it comes up, and not where the press is '
      'taken away', (tester) async {
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.desktop,
      overrides: [settingsInOnePane],
    );
    app.router.go(settingsPage);
    await tester.pumpAndSettle();
    Future<TestGesture> down() async {
      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kBackMouseButton,
      );
      addTearDown(mouse.removePointer);
      await mouse.down(const Offset(400, 400));
      await tester.pumpAndSettle();
      expect(app.location, settingsPage);
      return mouse;
    }

    await (await down()).cancel();
    await tester.pumpAndSettle();
    expect(app.location, settingsPage);
    await (await down()).up();
    await tester.pumpAndSettle();
    expect(app.location, '/settings');
  }, variant: TargetPlatformVariant.desktop());
  testWidgets('desktop, right-to-left: the same keys, the same result', (
    tester,
  ) async {
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.desktop,
      textDirection: TextDirection.rtl,
      location: settingsPage,
      overrides: [settingsInOnePane],
    );
    await _altLeft(tester);
    expect(app.location, '/settings');
  });
  testWidgets(
    'TV with a keyboard: Esc follows the TV ladder like the remote\'s Back',
    (tester) async {
      await pumpRouterApp(
        tester,
        preset: FormFactorPreset.tv,
        location: '/settings',
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expectFocus('rail.settings');
    },
  );
  test('a PlayerOnTop made before the first route is false', () {
    final router = GoRouter(
      routes: [GoRoute(path: '/', builder: (_, _) => const SizedBox())],
    ); // never pumped
    addTearDown(router.dispose);
    final onTop = PlayerOnTop(router);
    addTearDown(onTop.dispose);
    expect(onTop.value, isFalse);
  });

  // Beyond the brief's eight: what they do not reach.

  group('BackShortcuts', () {
    testWidgets('in a text field on a page, Esc goes back and Alt+← stays with '
        'the field', (tester) async {
      // A page and not an overlay: an overlay's own dismiss action is enabled,
      // so Esc leaves the overlay to it, and a page's is the one that goes back
      // (1E Rulings 51 and 54).
      final app = await pumpRouterApp(tester, preset: FormFactorPreset.desktop);
      await _pushRoutePage(tester, app, const TextField(autofocus: true));
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).focusNode,
        isA<FocusNode>().having((n) => n.hasPrimaryFocus, 'has focus', isTrue),
      );
      await _altLeft(tester);
      expect(find.byType(EditableText), findsOneWidget);
      await _esc(tester);
      expect(find.byType(EditableText), findsNothing);
      expect((app.location, app.exits), ('/home', 0));
    });

    // Ruling 51: Esc first offers DismissIntent to the control that has focus.
    // The app runs on a dispatcher that records the Backs it is asked for and
    // pops nothing, so a test sees which of the two took the key.

    testWidgets('Esc first offers DismissIntent: a dialog is closed by its own '
        'dismiss action, and no Back is asked for', (tester) async {
      final (app, dispatcher) = await _pumpRecording(
        tester,
        location: developerPage,
      );
      await _openLinkEntry(tester);
      expect(find.byType(EditableText), findsOneWidget);
      await _esc(tester);
      expect(find.byType(EditableText), findsNothing);
      expect(dispatcher.asked, isEmpty);
      expect(app.location, developerPage);
    });

    testWidgets(
      'Esc closes the options of an Autocomplete, and the page stays',
      (tester) async {
        final (app, dispatcher) = await _pumpRecording(tester);
        await _pushPage(
          tester,
          app,
          Autocomplete<String>(
            optionsBuilder: (value) => [
              'alpha',
              'alps',
            ].where((option) => option.startsWith(value.text)),
          ),
        );
        await tester.enterText(find.byType(TextField), 'al');
        await tester.pumpAndSettle();
        expect(
          find.text('alpha'),
          findsOneWidget,
          reason: 'the options are showing',
        );
        await _esc(tester);
        expect(find.text('alpha'), findsNothing);
        expect(
          find.byType(TextField),
          findsOneWidget,
          reason: 'the page stays',
        );
        expect(dispatcher.asked, isEmpty);
      },
    );

    testWidgets('Esc invokes an enabled DismissIntent action above the focused '
        'control, and the page stays; Alt+← and the mouse button are still '
        'Backs', (tester) async {
      final (app, dispatcher) = await _pumpRecording(tester);
      var dismissed = 0;
      await _pushPage(
        tester,
        app,
        Actions(
          actions: <Type, Action<Intent>>{
            DismissIntent: CallbackAction<DismissIntent>(
              onInvoke: (_) {
                dismissed++;
                return null;
              },
            ),
          },
          child: const Focus(
            autofocus: true,
            child: SizedBox.expand(key: Key('control')),
          ),
        ),
      );
      expect(
        Focus.of(tester.element(find.byKey(const Key('control'))))
            .hasPrimaryFocus,
        isTrue,
      );
      await _esc(tester);
      expect(dismissed, 1);
      expect(find.byKey(const Key('control')), findsOneWidget);
      expect(dispatcher.asked, isEmpty);
      // Only Esc is a dismiss key: the others go back wherever they are.
      await _altLeft(tester);
      expect((dismissed, dispatcher.asked.length), (1, 1));
      await _mouseBack(tester);
      expect((dismissed, dispatcher.asked.length), (1, 2));
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    testWidgets('Esc in a text field invokes the enabled DismissIntent action '
        'above the field, and the page stays', (tester) async {
      final (app, dispatcher) = await _pumpRecording(tester);
      var dismissed = 0;
      await _pushPage(
        tester,
        app,
        Actions(
          actions: <Type, Action<Intent>>{
            DismissIntent: CallbackAction<DismissIntent>(
              onInvoke: (_) {
                dismissed++;
                return null;
              },
            ),
          },
          child: const TextField(autofocus: true),
        ),
      );
      expect(
        tester.widget<EditableText>(find.byType(EditableText)).focusNode,
        isA<FocusNode>().having((n) => n.hasPrimaryFocus, 'has focus', isTrue),
      );
      await _esc(tester);
      expect(dismissed, 1);
      expect(find.byType(EditableText), findsOneWidget);
      expect(dispatcher.asked, isEmpty);
    });

    testWidgets('Esc goes back when nothing above the control can be '
        'dismissed: a plain page, and a page under a DismissIntent action that '
        'is disabled', (tester) async {
      final (app, dispatcher) = await _pumpRecording(tester);
      await _pushPage(
        tester,
        app,
        const Focus(autofocus: true, child: SizedBox.expand()),
      );
      await _esc(tester);
      expect(dispatcher.asked, [same(app.router)]);
      final disabled = _NeverDismiss();
      await _pushPage(
        tester,
        app,
        Actions(
          actions: <Type, Action<Intent>>{DismissIntent: disabled},
          child: const Focus(autofocus: true, child: SizedBox.expand()),
        ),
      );
      await _esc(tester);
      expect(dispatcher.asked, [same(app.router), same(app.router)]);
      expect(disabled.invoked, 0);
    });

    // A control shows its tooltip at once on keyboard focus. Flutter 3.50 hides
    // a tooltip on Esc before the focus tree hears the key, and keeps it
    // (#193192); the kit hands the key on to the focus tree, along Flutter's
    // own walk.
    testWidgets(
      'Esc goes back in one press while the control\'s tooltip shows, and hides it',
      (tester) async {
        final (app, dispatcher) = await _pumpRecording(tester);
        // A plain page: nothing above the control can be dismissed.
        await _pushPage(tester, app, _tooltipped('Close'));
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expect(find.text('Close'), findsOneWidget, reason: 'keyboard focus');
        await _esc(tester);
        expect(dispatcher.asked, [same(app.router)]);
        expect(find.text('Close'), findsNothing);
      },
    );

    // A guard, not a red test: an open MenuAnchor carries its own Esc shortcut
    // nearer the focus than these, and keeps the key whatever they do.
    testWidgets('Esc closes an open MenuAnchor, and the page stays', (
      tester,
    ) async {
      final (app, dispatcher) = await _pumpRecording(tester);
      await _pushPage(
        tester,
        app,
        MenuAnchor(
          menuChildren: [
            MenuItemButton(onPressed: () {}, child: const Text('Item')),
          ],
          builder: (context, controller, child) => TextButton(
            autofocus: true,
            onPressed: controller.open,
            child: const Text('Menu'),
          ),
        ),
      );
      await tester.tap(find.text('Menu'));
      await tester.pumpAndSettle();
      expect(find.text('Item'), findsOneWidget, reason: 'the menu is open');
      await _esc(tester);
      expect(find.text('Item'), findsNothing);
      expect(find.text('Menu'), findsOneWidget, reason: 'the page stays');
      expect(dispatcher.asked, isEmpty);
    });

    testWidgets('the back button goes down on the app\'s router wherever the '
        'pointer is, even where nothing under the shortcuts takes it', (
      tester,
    ) async {
      final router = GoRouter(
        routes: [GoRoute(path: '/', builder: (_, _) => const SizedBox())],
      );
      addTearDown(router.dispose);
      final dispatcher = _RecordingDispatcher();
      final overrides = <Override>[
        appRouterProvider.overrideWithValue(router),
        backDispatcherProvider.overrideWithValue(dispatcher),
      ];
      await pumpNf(
        tester,
        const SizedBox(),
        above: (app) => ProviderScope(overrides: overrides, child: app),
        // No navigator below the shortcuts, and nothing in their child that
        // hits a pointer: the listener has to take it on its own.
        around: (_) => const BackShortcuts(child: SizedBox.expand()),
      );
      final mouse = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kBackMouseButton,
      );
      addTearDown(mouse.removePointer);
      await mouse.down(const Offset(100, 100));
      await mouse.up();
      expect(dispatcher.asked, [same(router)]);
    }, variant: TargetPlatformVariant.desktop());

    for (final (name, back) in [
      ('Esc', _esc),
      ('the mouse back button', _mouseBack),
    ]) {
      testWidgets('$name closes an overlay before the page under it', (
        tester,
      ) async {
        final app = await pumpRouterApp(
          tester,
          preset: FormFactorPreset.desktop,
          location: developerPage,
          overrides: [settingsInOnePane],
        );
        await _openLinkEntry(tester);
        expect(find.byType(EditableText), findsOneWidget);
        await back(tester);
        expect(find.byType(EditableText), findsNothing);
        expect(app.location, developerPage);
        await back(tester);
        expect(app.location, developerPageParent);
      }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
    }

    testWidgets('keys that are not Back leave the page alone: ← by itself, '
        'Alt+→, Ctrl+←, Alt+Shift+← and Shift+Esc', (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.desktop,
        location: settingsPage,
        overrides: [settingsInOnePane],
      );
      await _chord(tester, [], LogicalKeyboardKey.arrowLeft);
      await _chord(tester, [
        LogicalKeyboardKey.altLeft,
      ], LogicalKeyboardKey.arrowRight);
      await _chord(tester, [
        LogicalKeyboardKey.controlLeft,
      ], LogicalKeyboardKey.arrowLeft);
      await _chord(tester, [
        LogicalKeyboardKey.altLeft,
        LogicalKeyboardKey.shiftLeft,
      ], LogicalKeyboardKey.arrowLeft);
      await _chord(tester, [
        LogicalKeyboardKey.shiftLeft,
      ], LogicalKeyboardKey.escape);
      expect((app.location, app.exits), (settingsPage, 0));
    });

    testWidgets('the mouse buttons that are not Back leave the page alone', (
      tester,
    ) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.desktop,
        location: settingsPage,
        overrides: [settingsInOnePane],
      );
      for (final button in [
        kPrimaryMouseButton,
        kSecondaryMouseButton,
        kMiddleMouseButton,
        kForwardMouseButton,
      ]) {
        final mouse = await tester.createGesture(
          kind: PointerDeviceKind.mouse,
          buttons: button,
        );
        addTearDown(mouse.removePointer);
        // Empty page, far from the rows and the Back button.
        await mouse.down(const Offset(1200, 700));
        await mouse.up();
        await tester.pumpAndSettle();
        expect(app.location, settingsPage, reason: 'button $button');
      }
      expect(app.exits, 0);
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));

    // Ruling 52: the mouse's button acts on a desktop only.
    testWidgets(
      'on Android, iOS and Fuchsia the mouse back button is left to the system',
      (tester) async {
        // Android turns it into its own Back, so the app acting as well would
        // pop twice.
        final (app, dispatcher) = await _pumpRecording(
          tester,
          preset: FormFactorPreset.tabletLandscape,
          location: settingsPage,
        );
        await _mouseBack(tester);
        expect(dispatcher.asked, isEmpty);
        expect((app.location, app.exits), (settingsPage, 0));
      },
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.iOS,
        TargetPlatform.fuchsia,
      }),
    );

    testWidgets(
      'at the root of the default tab they do nothing, and the app stays',
      (tester) async {
        final app = await pumpRouterApp(
          tester,
          preset: FormFactorPreset.desktop,
        );
        // The mouse's button is a desktop's (1E Ruling 52).
        final desktop = defaultTargetPlatform != TargetPlatform.android;
        for (final back in [_esc, _altLeft, if (desktop) _mouseBack]) {
          await back(tester);
          expect((app.location, app.exits), ('/home', 0));
        }
      },
      // Android is where the shell hands the system a Back that nothing took,
      // so that it can leave; the others keep it (1E Ruling 50).
      variant: const TargetPlatformVariant({
        TargetPlatform.android,
        TargetPlatform.linux,
      }),
    );

    for (final (name, modifiers, key) in [
      ('Esc', <LogicalKeyboardKey>[], LogicalKeyboardKey.escape),
      ('Alt+←', [LogicalKeyboardKey.altLeft], LogicalKeyboardKey.arrowLeft),
    ]) {
      testWidgets('a held $name is one Back: on a TV it climbs one rung of '
          'the ladder, not the whole of it', (tester) async {
        final app = await pumpRouterApp(
          tester,
          preset: FormFactorPreset.tv,
          location: '/settings',
        );
        expectFocus(settingsFirstStop);
        // Each event gets its frames, as a held key does: focus asked for by a
        // rung is in place before the key repeats.
        Future<void> frames() async {
          await tester.pump();
          await tester.pump();
        }

        for (final modifier in modifiers) {
          await tester.sendKeyDownEvent(modifier);
        }
        await tester.sendKeyDownEvent(key);
        await frames();
        for (var repeat = 0; repeat < 3; repeat++) {
          await tester.sendKeyRepeatEvent(key);
          await frames();
        }
        await tester.sendKeyUpEvent(key);
        for (final modifier in modifiers) {
          await tester.sendKeyUpEvent(modifier);
        }
        await tester.pumpAndSettle();
        expectFocus('rail.settings');
        expect((app.location, app.exits), ('/settings', 0));
      });
    }

    testWidgets('TV: Esc climbs from an overlay to the exit one rung at a '
        'time, as the remote\'s Back does', (tester) async {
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
        await _esc(tester);
        expectFocus(expected);
        expect(('${app.router.state.uri}', app.exits), (location, 0));
      }
      await _esc(tester);
      expect(app.exits, 1);
    });

    testWidgets('while the player is on top the keys go on to whatever has '
        'them next, and once it closes they are taken again', (tester) async {
      final app = await pumpRouterApp(
        tester,
        preset: FormFactorPreset.desktop,
        location: settingsPage,
        overrides: [settingsInOnePane],
      );
      Future<bool> altLeftTaken() async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        final taken = await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await tester.pumpAndSettle();
        return taken;
      }

      // A page is under the keys: they are taken.
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.escape), isTrue);
      await tester.pumpAndSettle();
      expect(app.location, '/settings');
      app.router.go(settingsPage);
      await tester.pumpAndSettle();
      expect(await altLeftTaken(), isTrue);
      expect(app.location, '/settings');

      unawaited(app.container.read(appNavigatorProvider).openPlayer(_launch()));
      await tester.pumpAndSettle();
      expect(app.location, kPlayerPath);
      expect(await tester.sendKeyEvent(LogicalKeyboardKey.escape), isFalse);
      expect(await altLeftTaken(), isFalse);

      app.router.pop();
      await tester.pumpAndSettle();
      expect(app.location, '/settings');
      app.router.go(settingsPage);
      await tester.pumpAndSettle();
      await _esc(tester);
      expect(app.location, '/settings');
      app.router.go(settingsPage);
      await tester.pumpAndSettle();
      await _mouseBack(tester);
      expect(app.location, '/settings');
    }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
  });

  // Ruling 54: every page of the router answers the dismiss key with a
  // keyboard's Back. A chain of the framework's actions that pass the intent on
  // (a text field, a SelectionArea, an Autocomplete) ends at the page, and goes
  // back, where it used to end at the route's disabled action and go nowhere.
  group('a page\'s own answer to Esc', () {
    testWidgets('Esc with focus in a SelectionArea goes back', (tester) async {
      final (app, dispatcher) = await _pumpRecording(tester);
      final focus = FocusNode(debugLabel: 'selection');
      addTearDown(focus.dispose);
      await _pushRoutePage(
        tester,
        app,
        SelectionArea(focusNode: focus, child: const Text('selectable')),
      );
      focus.requestFocus();
      await tester.pump();
      expect(focus.hasPrimaryFocus, isTrue);
      await _esc(tester);
      expect(dispatcher.asked, [same(app.router)]);
    });

    testWidgets('Esc in an Autocomplete whose options are hidden goes back', (
      tester,
    ) async {
      final (app, dispatcher) = await _pumpRecording(tester);
      await _pushRoutePage(tester, app, _autocomplete());
      await tester.tap(find.byType(TextField));
      await tester.pump();
      expect(find.text('alpha'), findsNothing, reason: 'nothing typed yet');
      await _esc(tester);
      expect(dispatcher.asked, [same(app.router)]);
    });

    testWidgets(
      'Esc in an Autocomplete with its options showing closes them first, and '
      'the next Esc goes back',
      (tester) async {
        final (app, dispatcher) = await _pumpRecording(tester);
        await _pushRoutePage(tester, app, _autocomplete());
        await tester.enterText(find.byType(TextField), 'al');
        await tester.pumpAndSettle();
        expect(find.text('alpha'), findsOneWidget, reason: 'options showing');
        await _esc(tester);
        expect(find.text('alpha'), findsNothing);
        expect(
          dispatcher.asked,
          isEmpty,
          reason: 'the first Esc was the options\'',
        );
        await _esc(tester);
        expect(dispatcher.asked, [same(app.router)]);
      },
    );

    testWidgets(
      'Esc in a text field goes back, and Alt+← stays with the field',
      (tester) async {
        final (app, dispatcher) = await _pumpRecording(tester);
        await _pushRoutePage(tester, app, const TextField(autofocus: true));
        await _esc(tester);
        expect(dispatcher.asked, [same(app.router)]);
        await _altLeft(tester);
        expect(dispatcher.asked, hasLength(1), reason: 'Alt+← is the field\'s');
      },
    );

    testWidgets('Esc on a plain control goes back too, by the page\'s action', (
      tester,
    ) async {
      final (app, dispatcher) = await _pumpRecording(tester);
      await _pushRoutePage(
        tester,
        app,
        const Focus(autofocus: true, child: SizedBox.expand()),
      );
      await _esc(tester);
      expect(dispatcher.asked, [same(app.router)], reason: 'once');
    });

    testWidgets('a held Esc is one Back: the pages under the first stay', (
      tester,
    ) async {
      final app = await pumpRouterApp(tester, preset: FormFactorPreset.desktop);
      await _pushRoutePage(
        tester,
        app,
        const TextField(key: Key('lower'), autofocus: true),
      );
      await _pushRoutePage(
        tester,
        app,
        const TextField(key: Key('upper'), autofocus: true),
      );
      await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
      for (var repeat = 0; repeat < 3; repeat++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        await tester.pump();
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('upper')), findsNothing, reason: 'popped');
      expect(find.byKey(const Key('lower')), findsOneWidget, reason: 'kept');
      // A press after the release is a new Back.
      await _esc(tester);
      expect(find.byKey(const Key('lower')), findsNothing);
    });

    // A control shows its tooltip as soon as the keys are on it, and the app's root
    // (WidgetsApp) keeps Esc while a tooltip fades. The page's action has the key
    // before that: who steers with a phone's Back alone presses it once (the owner,
    // 28 December 2026). Before, the first press only hid the tooltip.
    testWidgets(
      'Esc to the page\'s own action goes back in one press while a tooltip shows, and hides it',
      (tester) async {
        final (app, dispatcher) = await _pumpRecording(tester);
        await _pushRoutePage(tester, app, _tooltipped('Close'));
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expect(find.text('Close'), findsOneWidget, reason: 'keyboard focus');
        await _esc(tester);
        expect(dispatcher.asked, [same(app.router)]);
        expect(find.text('Close'), findsNothing);
      },
    );

    // The kit hands Esc on from an early key handler, which may run before the
    // page's own. A tooltip that starts to show as a repeat comes hides at
    // once, and the repeat goes on to the page's action, which must know it for
    // a repeat.
    testWidgets(
      'a held Esc is one Back, also when a tooltip starts to show as a repeat comes',
      (tester) async {
        final app = await pumpRouterApp(
          tester,
          preset: FormFactorPreset.desktop,
        );
        await _pushRoutePage(tester, app, _tooltipped('Lower'));
        await _pushRoutePage(
          tester,
          app,
          const Focus(
            autofocus: true,
            child: SizedBox.expand(key: Key('upper')),
          ),
        );
        await tester.sendKeyDownEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('upper')), findsNothing, reason: 'popped');
        expect(find.byKey(const Key('Lower')), findsOneWidget);
        expect(
          FocusManager.instance.primaryFocus?.debugLabel,
          'NfInteractive',
          reason: 'focus is back on the control under the page that went',
        );
        tester
            .state<TooltipState>(
              find.ancestor(
                of: find.byKey(const Key('Lower')),
                matching: find.byType(Tooltip),
              ),
            )
            .ensureTooltipVisible();
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        await tester.sendKeyUpEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('Lower')), findsOneWidget, reason: 'kept');
      },
    );

    testWidgets(
      'a dialog over the page is closed by its own action, the page\'s is not asked',
      (tester) async {
        final (app, dispatcher) = await _pumpRecording(
          tester,
          location: developerPage,
        );
        await _openLinkEntry(tester);
        expect(find.byType(EditableText), findsOneWidget);
        await _esc(tester);
        expect(find.byType(EditableText), findsNothing);
        expect(dispatcher.asked, isEmpty);
        expect(app.location, developerPage);
      },
    );

    testWidgets(
      'a dialog closes in one press while the tooltip of a control in it shows',
      (tester) async {
        final (app, dispatcher) = await _pumpRecording(tester);
        unawaited(
          showDialog<void>(
            context: app.router.routerDelegate.navigatorKey.currentContext!,
            builder: (_) => _tooltipped('Close'),
          ),
        );
        await tester.pumpAndSettle();
        await press(tester, 'D');
        await tester.pumpAndSettle();
        expect(find.text('Close'), findsOneWidget, reason: 'keyboard focus');
        await _esc(tester);
        expect(find.byKey(const Key('Close')), findsNothing);
        expect(find.text('Close'), findsNothing);
        expect(dispatcher.asked, isEmpty);
      },
    );

    testWidgets(
      'while the player is on top the page\'s action stands down, and a page over it keeps Esc',
      (tester) async {
        final (app, dispatcher) = await _pumpRecording(tester);
        unawaited(
          app.container.read(appNavigatorProvider).openPlayer(_launch()),
        );
        await tester.pumpAndSettle();
        expect(app.container.read(playerOnTopProvider).value, isTrue);
        // A page over the player, with a plain control that has focus: the
        // nearest action for the intent is the page's own.
        await _pushRoutePage(
          tester,
          app,
          const Focus(
            autofocus: true,
            child: SizedBox.expand(key: Key('over')),
          ),
        );
        await _esc(tester);
        expect(dispatcher.asked, isEmpty);
        expect(find.byKey(const Key('over')), findsOneWidget);
      },
    );

    // The leaving player is in the tree until its exit has ended, and no play
    // opens another meanwhile, but the keys are the page's again at once.
    testWidgets(
      'as the player leaves, Esc in a text field on the page under it '
      'goes back at once',
      (tester) async {
        final (app, dispatcher) = await _pumpRecording(tester);
        await _pushRoutePage(tester, app, const TextField(autofocus: true));
        unawaited(
          app.container.read(appNavigatorProvider).openPlayer(_launch()),
        );
        await tester.pumpAndSettle();
        app.router.pop();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 60));
        expect(
          find.byType(PlayerProbe, skipOffstage: false),
          findsOneWidget,
          reason: 'it is leaving',
        );
        await _esc(tester);
        expect(dispatcher.asked, [same(app.router)]);
      },
    );

    testWidgets(
      'the pages of the route table have it, and the shell\'s own page, which holds the TV rail, does not',
      (tester) async {
        await pumpRouterApp(
          tester,
          preset: FormFactorPreset.tv,
          location: '/settings',
        );
        expect(
          find.ancestor(
            of: find.byType(SettingsScreen),
            matching: find.byType(BackOnDismiss),
          ),
          findsOneWidget,
        );
        expect(
          find.ancestor(
            of: find.byType(NfTvRail),
            matching: find.byType(BackOnDismiss),
          ),
          findsNothing,
          reason: 'Esc on the rail is BackShortcuts\' own',
        );
        expect(
          find.descendant(
            of: find.byType(BackOnDismiss),
            matching: find.byType(NfTvRail),
          ),
          findsNothing,
        );
        expect(
          find.byType(BackOnDismiss),
          findsOneWidget,
          reason: 'the tab\'s',
        );
      },
    );

    // Where the action cannot reach. A chain of actions that pass the intent on
    // stops at one that does not, and a disabled action in the way ends it
    // too. Esc does what it does for such a control, and nothing more.
    testWidgets(
      'a DropdownMenu with its menu closed keeps Esc, and an open one closes first',
      (tester) async {
        final (app, dispatcher) = await _pumpRecording(tester);
        await _pushRoutePage(
          tester,
          app,
          const Align(
            alignment: Alignment.topLeft,
            child: DropdownMenu<String>(
              dropdownMenuEntries: [
                DropdownMenuEntry(value: 'one', label: 'One'),
                DropdownMenuEntry(value: 'two', label: 'Two'),
              ],
            ),
          ),
        );
        await tester.tap(find.byType(TextField));
        await tester.pumpAndSettle();
        // Its menu is open on focus. The first Esc closes it.
        await _esc(tester);
        expect(dispatcher.asked, isEmpty, reason: 'the menu\'s');
        await _esc(tester);
        expect(
          dispatcher.asked,
          isEmpty,
          reason:
              'closed, its action takes the key and passes nothing on: the '
              'documented limit',
        );
      },
    );

    testWidgets(
      'a Scaffold inside a page ends a chain at its own action, unless the '
      'page inside it has the answer too',
      (tester) async {
        final (app, dispatcher) = await _pumpRecording(tester);
        await _pushRoutePage(
          tester,
          app,
          const Scaffold(body: TextField(autofocus: true)),
        );
        await _esc(tester);
        expect(dispatcher.asked, isEmpty, reason: 'the limit');
        await _pushRoutePage(
          tester,
          app,
          const Scaffold(
            body: BackOnDismiss(child: TextField(autofocus: true)),
          ),
        );
        await _esc(tester);
        expect(dispatcher.asked, [same(app.router)]);
      },
    );
  });

  group('PlayerOnTop', () {
    testWidgets('it is true while the player is pushed and false once the '
        'player closes, and it tells its listeners of those two changes '
        'only', (tester) async {
      final app = await pumpRouterApp(tester);
      final onTop = app.container.read(playerOnTopProvider);
      expect(onTop.value, isFalse);
      final told = <bool>[];
      onTop.addListener(() => told.add(onTop.value));
      app.router.go(settingsPage);
      await tester.pumpAndSettle();
      app.router.go('/library');
      await tester.pumpAndSettle();
      expect(told, isEmpty, reason: 'pages and tabs are not the player');
      unawaited(app.container.read(appNavigatorProvider).openPlayer(_launch()));
      await tester.pumpAndSettle();
      expect(onTop.value, isTrue);
      expect(told, [true]);
      // A route over the player that the router does not know, as the player's
      // own panels are: the player is still the page on top.
      final navigator = app.router.routerDelegate.navigatorKey.currentState!;
      unawaited(
        navigator.push<void>(
          MaterialPageRoute<void>(builder: (_) => const SizedBox()),
        ),
      );
      await tester.pumpAndSettle();
      expect(onTop.value, isTrue);
      navigator.pop();
      await tester.pumpAndSettle();
      expect(onTop.value, isTrue);
      expect(told, [true]);
      app.router.pop();
      await tester.pumpAndSettle();
      expect(onTop.value, isFalse);
      expect(told, [true, false]);
    });

    testWidgets('a notifier made while the player is up is true at once', (
      tester,
    ) async {
      final app = await pumpRouterApp(tester);
      unawaited(app.container.read(appNavigatorProvider).openPlayer(_launch()));
      await tester.pumpAndSettle();
      final made = PlayerOnTop(app.router);
      addTearDown(made.dispose);
      expect(made.value, isTrue);
    });

    testWidgets('a change that is waiting to be read when the notifier is '
        'disposed is dropped', (tester) async {
      final app = await pumpRouterApp(tester);
      final made = PlayerOnTop(app.router);
      // The router tells its listeners at once, so the read is queued, and the
      // notifier goes before it runs, as the container's does at the end of a
      // test or of the app.
      unawaited(app.router.push(kPlayerPath, extra: _launch()));
      made.dispose();
      await tester.pumpAndSettle();
      expect(app.location, kPlayerPath);
    });

    testWidgets('the router parses its first page while the app is being '
        'built: a listener above it is not told then, and the value follows '
        'once the build is done', (tester) async {
      bool? seenWhenThePageBuilt;
      late final PlayerOnTop onTop;
      final router = GoRouter(
        initialLocation: kPlayerPath,
        routes: [
          GoRoute(
            path: kPlayerPath,
            builder: (_, _) {
              seenWhenThePageBuilt = onTop.value;
              return const SizedBox();
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      onTop = PlayerOnTop(router);
      addTearDown(onTop.dispose);
      expect(onTop.value, isFalse, reason: 'no page has been parsed yet');
      // As the toast host stands: above the router, listening to the value and
      // rebuilding for it. A setState while the router is parsing in its
      // didChangeDependencies is an error, which the test reports.
      final built = <bool>[];
      await tester.pumpWidget(
        ValueListenableBuilder<bool>(
          valueListenable: onTop,
          builder: (_, value, _) {
            built.add(value);
            return MaterialApp.router(routerConfig: router);
          },
        ),
      );
      expect(
        seenWhenThePageBuilt,
        isFalse,
        reason: 'the read waits for the build to end',
      );
      expect(onTop.value, isTrue);
      await tester.pump();
      expect(built, [false, true]);
    });

    testWidgets('only the player route is the player: a page whose path only '
        'starts like it is not', (tester) async {
      final router = GoRouter(
        initialLocation: '/players',
        routes: [
          GoRoute(path: '/players', builder: (_, _) => const SizedBox()),
          GoRoute(path: kPlayerPath, builder: (_, _) => const SizedBox()),
        ],
      );
      addTearDown(router.dispose);
      final onTop = PlayerOnTop(router);
      addTearDown(onTop.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      expect(onTop.value, isFalse);
      router.go(kPlayerPath);
      await tester.pumpAndSettle();
      expect(onTop.value, isTrue);
      router.go('/players');
      await tester.pumpAndSettle();
      expect(onTop.value, isFalse);
    });

    test('the provider is one notifier for the life of its container, and '
        'the container disposes it', () async {
      final router = GoRouter(
        routes: [GoRoute(path: '/', builder: (_, _) => const SizedBox())],
      );
      addTearDown(router.dispose);
      final container = ProviderContainer(
        overrides: [appRouterProvider.overrideWithValue(router)],
      );
      final onTop = container.read(playerOnTopProvider);
      // A provider that is not kept alive goes in this turn of the event loop.
      await Future<void>.delayed(Duration.zero);
      expect(container.read(playerOnTopProvider), same(onTop));
      container.dispose();
      expect(() => onTop.addListener(() {}), throwsFlutterError);
    });
  });
}

/// An `Autocomplete` of two options, which show once the field has text.
Widget _autocomplete() => Autocomplete<String>(
  optionsBuilder: (value) => value.text.isEmpty
      ? const <String>[]
      : ['alpha', 'alps'].where((option) => option.startsWith(value.text)),
);
