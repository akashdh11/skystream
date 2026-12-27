// The macOS menu bar (task 1G-9): the SkyStream and Window menus, Stay on Top
// and what it asks of the window, the app's language, and the other platforms,
// which get their child as it is. `AlwaysOnTop`, the setting behind Stay on Top,
// is tested at its own provider.
//
// Two platform channels are answered, because the menu reaches the platform
// through them, and both record what they are sent:
//   - `flutter/menu`: every build of a `PlatformMenuBar` sends the whole menu
//     there, so the tests can read what the platform was given;
//   - `window_manager`: what Stay on Top asks of the window.
// So nothing here touches a real window or a real menu.
import 'dart:async' show runZonedGuarded;

import 'package:flutter/services.dart'
    show
        LogicalKeyboardKey,
        MethodCall,
        MethodChannel,
        PlatformException,
        SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart'
    show SharedPreferencesOptions;
import 'package:sky_data/sky_data.dart' show PrefKeys, Preferences;
import 'package:skystream/app/desktop/mac_menu_bar.dart';
import 'package:skystream/app/desktop/window_state.dart';
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/l10n/app_locale.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;

import '../support/test_preferences.dart';

const _window = MethodChannel('window_manager');

/// A widget the menu bar is given as its child, to find it again.
const _app = ValueKey<String>('app');

/// How a widget test fixes the app's locale, with `overrideWith`: the subclass
/// decides the locale, so the provider needs no preferences.
class _FixedLocale extends AppLocale {
  _FixedLocale(this._locale);

  final Locale _locale;

  @override
  Locale build() => _locale;
}

/// A store in memory whose bool writes fail, as a full disk fails them: a moment
/// after they are asked for, and with what it held kept as it was (backlog
/// g26).
final class _BoolWritesFail extends InMemorySharedPreferencesAsync {
  _BoolWritesFail.withData(super.data) : super.withData();

  @override
  Future<bool> setBool(
    String key,
    bool value,
    SharedPreferencesOptions options,
  ) async {
    await Future<void>.delayed(Duration.zero);
    throw StateError('the disk is full');
  }
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

  /// What the window manager was asked, in order.
  final windowCalls = <MethodCall>[];

  /// What reached the platform's menu: one `Menu.setMenus` for each build of the
  /// menu bar, and one to clear it.
  final menuCalls = <MethodCall>[];

  /// Whether the window manager refuses what it is asked.
  var windowRefuses = false;

  setUp(() {
    windowCalls.clear();
    menuCalls.clear();
    windowRefuses = false;
    // The device speaks English unless a test says otherwise.
    binding.platformDispatcher.localesTestValue = const [Locale('en', 'US')];
    final messenger = binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_window, (call) async {
      windowCalls.add(call);
      if (windowRefuses) throw PlatformException(code: 'refused');
      return null;
    });
    messenger.setMockMethodCallHandler(SystemChannels.menu, (call) async {
      menuCalls.add(call);
      return null;
    });
  });

  tearDown(() {
    binding.platformDispatcher.clearLocalesTestValue();
    final messenger = binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(_window, null);
    messenger.setMockMethodCallHandler(SystemChannels.menu, null);
  });

  /// Pumps the menu bar over preferences holding `always_on_top` as [onTop],
  /// with the app in [locale], and returns the preferences.
  Future<Preferences> pump(
    WidgetTester tester, {
    bool onTop = false,
    Locale locale = const Locale('en'),
    Widget child = const SizedBox(),
  }) async {
    final prefs = await testPreferences({'always_on_top': onTop});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          appLocaleProvider.overrideWith(() => _FixedLocale(locale)),
        ],
        child: MacMenuBar(child: child),
      ),
    );
    return prefs;
  }

  PlatformMenuBar menuBar(WidgetTester t) =>
      t.widget<PlatformMenuBar>(find.byType(PlatformMenuBar));
  List<String> labels(WidgetTester t) => [
    for (final m in menuBar(t).menus)
      if (m is PlatformMenu) m.label,
  ];
  PlatformMenu menu(WidgetTester t, int index) =>
      menuBar(t).menus[index] as PlatformMenu;
  PlatformMenuItem stayOnTop(WidgetTester t) =>
      (menuBar(t).menus.last as PlatformMenu).menus
          .whereType<PlatformMenuItem>()
          .last;

  /// The menus the platform was last sent, each as it reads it.
  List<Map<Object?, Object?>> sentMenus() => [
    for (final m
        in (menuCalls.last.arguments as Map<Object?, Object?>)['0']!
            as List<Object?>)
      m! as Map<Object?, Object?>,
  ];

  /// The label of the last item of the Window menu, as the platform was sent it.
  String sentStayOnTop() =>
      ((sentMenus().last['children']! as List<Object?>).last!
              as Map<Object?, Object?>)['label']!
          as String;

  testWidgets('macOS gets the SkyStream and Window menus and no Edit menu', (
    tester,
  ) async {
    await pump(tester);
    expect(labels(tester), ['SkyStream', 'Window']);
    expect(stayOnTop(tester).label, 'Stay on Top');
  }, variant: macOS);

  testWidgets('a window that stays on top offers to stop', (tester) async {
    await pump(tester, onTop: true);
    expect(stayOnTop(tester).label, 'Disable Stay on Top');
  }, variant: macOS);

  testWidgets('the menu speaks the app language', (tester) async {
    await pump(tester, locale: const Locale('hi'));
    expect(stayOnTop(tester).label, 'सबसे ऊपर रखें');
  }, variant: macOS);

  testWidgets('other platforms get the child unchanged', (tester) async {
    await pump(tester);
    expect(find.byType(PlatformMenuBar), findsNothing);
  }, variant: TargetPlatformVariant.only(TargetPlatform.windows));

  // The brief's four tests are above. What follows pins the rest of what the
  // brief says, and what its tests leave open.

  group('on macOS', () {
    testWidgets(
      'the SkyStream menu offers About, the three that hide and show, and Quit, '
      'and the Window menu Minimize, Zoom and Stay on Top, in that order',
      (tester) async {
        await pump(tester);

        /// What each item is: the kind of one the platform provides, the label
        /// of one Flutter does, and the items of a group in a list of its own.
        List<Object> contents(List<PlatformMenuItem> items) => [
          for (final item in items)
            switch (item) {
              PlatformProvidedMenuItem() => item.type,
              PlatformMenuItemGroup() => contents(item.members),
              _ => item.label,
            },
        ];
        expect(contents(menu(tester, 0).menus), [
          PlatformProvidedMenuItemType.about,
          [
            PlatformProvidedMenuItemType.hide,
            PlatformProvidedMenuItemType.hideOtherApplications,
            PlatformProvidedMenuItemType.showAllApplications,
          ],
          PlatformProvidedMenuItemType.quit,
        ]);
        expect(contents(menu(tester, 1).menus), [
          PlatformProvidedMenuItemType.minimizeWindow,
          PlatformProvidedMenuItemType.zoomWindow,
          'Stay on Top',
        ]);
      },
      variant: macOS,
    );

    testWidgets('Stay on Top is on Control-Command-T', (tester) async {
      await pump(tester);

      final shortcut = stayOnTop(tester).shortcut! as SingleActivator;
      expect(
        [
          shortcut.trigger,
          shortcut.meta,
          shortcut.control,
          shortcut.shift,
          shortcut.alt,
        ],
        [LogicalKeyboardKey.keyT, true, true, false, false],
      );
    }, variant: macOS);

    testWidgets(
      'no item takes a text-editing shortcut from the fields, and every item '
      'Flutter draws does something',
      (tester) async {
        await pump(tester);

        // v2's Edit menu held Undo and Redo on Command-Z and Shift-Command-Z,
        // enabled and doing nothing, and the platform gave those keys to the
        // menu before any text field saw them. Stay on Top's is the only one.
        final items = [
          for (final top in menuBar(tester).menus) ...[top, ...top.descendants],
        ];
        expect(
          [
            for (final item in items)
              if (item.shortcut case final SingleActivator s) s.trigger,
          ],
          [LogicalKeyboardKey.keyT],
        );
        expect(
          [
            for (final item in items)
              if (item is! PlatformMenu &&
                  item is! PlatformMenuItemGroup &&
                  item is! PlatformProvidedMenuItem &&
                  item.onSelected == null)
                item.label,
          ],
          isEmpty,
          reason: 'an item with no action is drawn disabled',
        );
      },
      variant: macOS,
    );

    testWidgets('the platform is sent the menu', (tester) async {
      await pump(tester);

      expect(menuCalls.last.method, 'Menu.setMenus');
      expect(
        [for (final m in sentMenus()) m['label']],
        ['SkyStream', 'Window'],
      );
      expect(sentStayOnTop(), 'Stay on Top');
    }, variant: macOS);

    testWidgets('the app is left as it is below the menu bar', (tester) async {
      await pump(tester, child: const SizedBox(key: _app));

      expect(find.byKey(_app), findsOneWidget);
    }, variant: macOS);

    for (final (tag, window, stay, disable) in const [
      ('en', 'Window', 'Stay on Top', 'Disable Stay on Top'),
      ('hi', 'विंडो', 'सबसे ऊपर रखें', 'सबसे ऊपर रखना बंद करें'),
      ('kn', 'ವಿಂಡೋ', 'ಮೇಲೆಯೇ ಇರಿಸಿ', 'ಮೇಲೆಯೇ ಇರಿಸುವುದನ್ನು ನಿಲ್ಲಿಸಿ'),
    ]) {
      testWidgets('the menu reads in $tag', (tester) async {
        await pump(tester, locale: Locale(tag));
        // The app's name is not translated.
        expect(labels(tester), ['SkyStream', window]);
        expect(stayOnTop(tester).label, stay);

        // A new tree: pumped over this one, the scope would be updated in
        // place, and the locale override, a new factory for a notifier that
        // already exists, would not be applied.
        await tester.pumpWidget(const SizedBox());
        await pump(tester, locale: Locale(tag), onTop: true);
        expect(stayOnTop(tester).label, disable);
      }, variant: macOS);
    }

    testWidgets(
      'a right-to-left language gets the same menus, and Stay on Top still works',
      (tester) async {
        // The platform draws the menu, and mirrors it for the system language;
        // what is the app's is each label and each action.
        for (final tag in ['ar', 'he', 'ur']) {
          await tester.pumpWidget(const SizedBox());
          await pump(tester, locale: Locale(tag));

          // The labels are the language's own, from its localizations. None
          // of the three has the menu translated yet, so today these read as
          // the English ones.
          final l10n = lookupAppLocalizations(Locale(tag));
          expect(labels(tester), [
            'SkyStream',
            l10n.menuWindow,
          ], reason: 'the app name, and the Window menu in $tag');
          expect(stayOnTop(tester).label, l10n.menuStayOnTop, reason: tag);
          expect(stayOnTop(tester).onSelected, isNotNull, reason: tag);
        }
      },
      variant: macOS,
    );

    testWidgets(
      'a language chosen while the app runs changes the menu at once',
      (tester) async {
        final prefs = await testPreferences();
        await tester.pumpWidget(
          ProviderScope(
            overrides: [preferencesProvider.overrideWithValue(prefs)],
            child: const MacMenuBar(child: SizedBox()),
          ),
        );
        expect(labels(tester), ['SkyStream', 'Window']);

        await prefs.set(PrefKeys.language, 'kn');
        await tester.pumpAndSettle();

        expect(labels(tester), ['SkyStream', 'ವಿಂಡೋ']);
        expect(stayOnTop(tester).label, 'ಮೇಲೆಯೇ ಇರಿಸಿ');
        expect(
          sentStayOnTop(),
          'ಮೇಲೆಯೇ ಇರಿಸಿ',
          reason: 'the platform was sent the new menu',
        );
      },
      variant: macOS,
    );

    testWidgets(
      'a setting written elsewhere, as the import writes it, changes the label',
      (tester) async {
        final prefs = await pump(tester);

        await prefs.setRaw('always_on_top', true);
        await tester.pumpAndSettle();
        expect(stayOnTop(tester).label, 'Disable Stay on Top');
        expect(
          sentStayOnTop(),
          'Disable Stay on Top',
          reason: 'the platform was sent the new menu',
        );

        await prefs.setRaw('always_on_top', false);
        await tester.pumpAndSettle();
        expect(stayOnTop(tester).label, 'Stay on Top');
        expect(sentStayOnTop(), 'Stay on Top');
      },
      variant: macOS,
    );

    testWidgets(
      'choosing Stay on Top pins the window, keeps the choice, and offers to '
      'stop; choosing it again lets go',
      (tester) async {
        final prefs = await pump(tester);

        // The platform calls `onSelected` and waits for nothing. What follows,
        // the window's answer, the write and the rebuild, takes a few turns, so
        // the test settles before it looks.
        stayOnTop(tester).onSelected!();
        await tester.pumpAndSettle();
        expect(windowCalls, [
          isMethodCall('setAlwaysOnTop', arguments: {'isAlwaysOnTop': true}),
        ]);
        expect(prefs.peek(PrefKeys.alwaysOnTop), isTrue);
        expect(stayOnTop(tester).label, 'Disable Stay on Top');

        stayOnTop(tester).onSelected!();
        await tester.pumpAndSettle();
        expect(windowCalls, hasLength(2));
        expect(
          windowCalls.last,
          isMethodCall('setAlwaysOnTop', arguments: {'isAlwaysOnTop': false}),
        );
        expect(prefs.peek(PrefKeys.alwaysOnTop), isFalse);
        expect(stayOnTop(tester).label, 'Stay on Top');
      },
      variant: macOS,
    );

    testWidgets(
      'a window that refuses Stay on Top leaves an unhandled error for the '
      'error capture, and changes nothing',
      (tester) async {
        final prefs = await pump(tester);
        windowRefuses = true;

        // The platform calls `onSelected` and waits for nothing, so what the
        // toggle throws reaches the zone it was called in, as the error capture
        // takes it in the app.
        final errors = <Object>[];
        runZonedGuarded(
          () => stayOnTop(tester).onSelected!(),
          (error, _) => errors.add(error),
        );
        await tester.pumpAndSettle();

        expect(errors, [isA<PlatformException>()]);
        expect(prefs.peek(PrefKeys.alwaysOnTop), isFalse);
        expect(stayOnTop(tester).label, 'Stay on Top');
      },
      variant: macOS,
    );

    testWidgets('new preferences under the same scope are read again', (
      tester,
    ) async {
      await pump(tester);
      expect(stayOnTop(tester).label, 'Stay on Top');

      // Pumped over the same tree, the scope takes the new value in place, and
      // the setting is built again over it.
      final other = await testPreferences({'always_on_top': true});
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesProvider.overrideWithValue(other),
            appLocaleProvider.overrideWith(
              () => _FixedLocale(const Locale('en')),
            ),
          ],
          child: const MacMenuBar(child: SizedBox()),
        ),
      );
      await tester.pump();
      expect(stayOnTop(tester).label, 'Disable Stay on Top');
    }, variant: macOS);
  });

  group('off macOS', () {
    final others = TargetPlatformVariant.all(excluding: {TargetPlatform.macOS});

    testWidgets('the child comes back as it is', (tester) async {
      await pump(tester, child: const SizedBox(key: _app));

      expect(find.byType(PlatformMenuBar), findsNothing);
      expect(find.byKey(_app), findsOneWidget);
    }, variant: others);

    testWidgets('it reads nothing, so a scope with no preferences is fine', (
      tester,
    ) async {
      // `preferencesProvider` throws until start-up overrides it, and the
      // language provider reads it: a widget that watched either would throw.
      await tester.pumpWidget(
        const ProviderScope(
          child: MacMenuBar(child: SizedBox(key: _app)),
        ),
      );

      expect(find.byKey(_app), findsOneWidget);
      expect(tester.takeException(), isNull);
    }, variant: others);
  });

  group('alwaysOnTopProvider', () {
    /// A container over [prefs], with the setting built, and each change to it
    /// added to [changes].
    ProviderContainer containerOver(Preferences prefs, [List<bool>? changes]) {
      final container = ProviderContainer(
        overrides: [preferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      container.listen(alwaysOnTopProvider, (_, next) => changes?.add(next));
      return container;
    }

    test('starts as the saved setting', () async {
      final saved = containerOver(
        await testPreferences({'always_on_top': true}),
      );
      expect(saved.read(alwaysOnTopProvider), isTrue);

      final unsaved = containerOver(await testPreferences());
      expect(
        unsaved.read(alwaysOnTopProvider),
        isFalse,
        reason: 'off by default',
      );
    });

    test('follows the setting when it is written elsewhere', () async {
      final prefs = await testPreferences();
      final changes = <bool>[];
      final container = containerOver(prefs, changes);

      // The v2 import writes each setting by its name, as `setRaw` does.
      await prefs.setRaw('always_on_top', true);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(alwaysOnTopProvider), isTrue);

      await prefs.set(PrefKeys.alwaysOnTop, false);
      await Future<void>.delayed(Duration.zero);
      expect(container.read(alwaysOnTopProvider), isFalse);
      expect(changes, [true, false], reason: 'one change for each write');
    });

    test(
      'toggle pins the window, saves the choice, and toggles back',
      () async {
        final prefs = await testPreferences();
        final container = containerOver(prefs);
        final notifier = container.read(alwaysOnTopProvider.notifier);

        await notifier.toggle();
        expect(windowCalls, [
          isMethodCall('setAlwaysOnTop', arguments: {'isAlwaysOnTop': true}),
        ]);
        expect(prefs.peek(PrefKeys.alwaysOnTop), isTrue);
        expect(container.read(alwaysOnTopProvider), isTrue);

        await notifier.toggle();
        expect(windowCalls, hasLength(2));
        expect(
          windowCalls.last,
          isMethodCall('setAlwaysOnTop', arguments: {'isAlwaysOnTop': false}),
        );
        expect(prefs.peek(PrefKeys.alwaysOnTop), isFalse);
        expect(container.read(alwaysOnTopProvider), isFalse);
      },
    );

    test('toggle takes a setting that was saved on as its start', () async {
      final prefs = await testPreferences({'always_on_top': true});
      final container = containerOver(prefs);

      await container.read(alwaysOnTopProvider.notifier).toggle();

      expect(windowCalls, [
        isMethodCall('setAlwaysOnTop', arguments: {'isAlwaysOnTop': false}),
      ]);
      expect(prefs.peek(PrefKeys.alwaysOnTop), isFalse);
    });

    test('a window that refuses is not saved as pinned', () async {
      final prefs = await testPreferences();
      final container = containerOver(prefs);
      windowRefuses = true;

      await expectLater(
        container.read(alwaysOnTopProvider.notifier).toggle(),
        throwsA(isA<PlatformException>()),
      );

      expect(prefs.peek(PrefKeys.alwaysOnTop), isFalse);
      expect(
        container.read(alwaysOnTopProvider),
        isFalse,
        reason: 'the menu goes on offering what the window can do',
      );
    });

    test('toggle surfaces a write that fails: the window has moved, the '
        'setting reads as it is, and the old value comes back at the next '
        'launch', () async {
      final store = _BoolWritesFail.withData(const {'always_on_top': false});
      SharedPreferencesAsyncPlatform.instance = store;
      final container = containerOver(await Preferences.open());

      await expectLater(
        container.read(alwaysOnTopProvider.notifier).toggle(),
        throwsA(isA<StateError>()),
      );
      // The setting follows the preferences' changes a turn after each write.
      await Future<void>.delayed(Duration.zero);

      expect(windowCalls, [
        isMethodCall('setAlwaysOnTop', arguments: {'isAlwaysOnTop': true}),
      ]);
      expect(
        container.read(alwaysOnTopProvider),
        isTrue,
        reason: "the preferences' cache took it, and the window is there",
      );
      final nextLaunch = await Preferences.open();
      expect(nextLaunch.peek(PrefKeys.alwaysOnTop), isFalse);
    });

    test('keeps the setting while nobody listens', () async {
      final prefs = await testPreferences({'always_on_top': true});
      final container = ProviderContainer(
        overrides: [preferencesProvider.overrideWithValue(prefs)],
      );
      addTearDown(container.dispose);
      final first = container.read(alwaysOnTopProvider.notifier);

      // An auto-disposed provider with no listener is gone by the next turn.
      await Future<void>.delayed(Duration.zero);

      expect(container.read(alwaysOnTopProvider.notifier), same(first));
    });

    test('a container that is gone no longer follows the setting', () async {
      final prefs = await testPreferences();
      final container = containerOver(prefs);
      container.read(alwaysOnTopProvider);

      container.dispose();

      // A change that reached a disposed notifier would throw from the stream's
      // listener, and fail the test as an uncaught error.
      await prefs.set(PrefKeys.alwaysOnTop, true);
      await Future<void>.delayed(Duration.zero);

      expect(
        prefs.peek(PrefKeys.alwaysOnTop),
        isTrue,
        reason: 'it was written',
      );
    });
  });
}
