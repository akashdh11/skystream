// The 1G fix wave: a link that comes while a start-up screen shows (PHASE-1-ORDER
// line 121, 1G-14 Step 8), and the tab the first launch after the update opens
// on (the final review's M2). Plan 2J adds a link to a title.
//
// While a start-up screen shows, the gate builds no router, and go_router's
// route information provider, with no listener, observes nothing: a link the
// platform pushed then was lost. The gate holds the latest one and replays it
// through the provider once the router is mounted, the path a platform push
// takes. And the router is built at the first frame, before the import writes
// the saved Default Home Screen tab: a launch with no link goes to it once the
// import is done.
//
// Each test pumps the app on its real router, as `pumpApp(realRouter: true)`
// does, and sends links as the embedding sends them: a `pushRouteInformation`
// on `flutter/navigation`.
import 'dart:async' show Completer, unawaited;

import 'package:flutter/services.dart' show JSONMethodCodec, MethodCall;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart' show GoRouter;
import 'package:sky_core/sky_core.dart' show StremioTitle;
import 'package:sky_data/sky_data.dart'
    show
        ImportProgress,
        ImportReport,
        ImportStep,
        PrefKeys,
        Preferences,
        V2ImportException,
        V2Importer;
import 'package:skystream/app/app.dart';
import 'package:skystream/app/bootstrap/app_startup.dart';
import 'package:skystream/app/bootstrap/default_home_from_prefs.dart'
    show defaultHomeFromPrefsProvider;
import 'package:skystream/app/bootstrap/migration_screen.dart';
import 'package:skystream/app/bootstrap/startup_phase.dart';
import 'package:skystream/app/router/app_router.dart'
    show ColdLink, appRouterProvider, coldLinkProvider;
import 'package:skystream/app/router/routes.dart' show kTitlePath;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/navigation/default_home_provider.dart'
    show defaultHomeDestinationProvider;
import 'package:skystream/features/title/title.dart' show TitleScreen;

import '../support/app_test_overrides.dart';

/// A start-up in the phase a test sets, which runs nothing.
class _Startup extends AppStartup {
  _Startup(this._initial);

  final StartupPhase _initial;

  @override
  StartupPhase build() => _initial;

  void emit(StartupPhase phase) => state = phase;

  @override
  Future<void> start() async {}
}

/// An importer that writes [writes] to the preferences, as the settings step
/// would, marks the import done, and reports nothing else.
class _WritingImporter extends Fake implements V2Importer {
  _WritingImporter(this._prefs, this.writes);

  final Preferences _prefs;
  final Map<String, Object> writes;

  /// Completed by a test that holds the import on its migration screen.
  Completer<void>? hold;

  /// Whether a run fails once it has written the settings.
  bool fail = false;

  @override
  Future<ImportReport> run({
    void Function(ImportProgress progress)? onProgress,
  }) async {
    for (final MapEntry(:key, :value) in writes.entries) {
      await _prefs.setRaw(key, value);
    }
    await hold?.future;
    if (fail) {
      throw const V2ImportException(ImportStep.history, 'StateError', 'x');
    }
    await _prefs.set(PrefKeys.v2ImportVersion, V2Importer.version);
    return const ImportReport(steps: {}, elapsed: Duration.zero);
  }

  @override
  Future<ImportStep?> giveUpOnNext() async {
    fail = false;
    return ImportStep.history;
  }

  @override
  void postpone() {}
}

/// Sends [uri] to the app as the embedding does, and answers whether an
/// observer took it.
Future<void> _link(WidgetTester tester, String uri) =>
    tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter/navigation',
      const JSONMethodCodec().encodeMethodCall(
        MethodCall('pushRouteInformation', {'location': uri, 'state': null}),
      ),
      (_) {},
    );

/// Pumps the app on its real router, resumed, over [more] on top of the
/// harness's overrides, and completes the first frame.
Future<ProviderContainer> _pump(
  WidgetTester tester, {
  List<Override> more = const [],
  Map<String, Object> prefs = const {},
  _WritingImporter Function(Preferences prefs)? importer,
}) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  final firstFrame = Completer<void>();
  final overrides = [
    ...await appTestOverrides(
      realRouter: true,
      firstFrame: firstFrame,
      prefs: prefs,
      importer: importer == null
          ? null
          : (ref) => importer(ref.watch(preferencesProvider)),
    ),
    ...more,
  ];
  await tester.pumpWidget(
    ProviderScope(overrides: overrides, child: const SkyStreamApp()),
  );
  firstFrame.complete();
  await tester.pump();
  return ProviderScope.containerOf(tester.element(find.byType(SkyStreamApp)));
}

GoRouter _router(ProviderContainer container) =>
    container.read(appRouterProvider);

/// The Default Home Screen tab as start-up gives it to the app: the saved
/// choice, followed as it changes (`appOverrides`). `appTestOverrides` leaves
/// it Home.
final Override _defaultHomeFromPrefs = defaultHomeDestinationProvider
    .overrideWith((ref) => ref.watch(defaultHomeFromPrefsProvider));

String _location(ProviderContainer container) =>
    _router(container).state.matchedLocation;

void main() {
  group('a link that comes while a start-up screen shows', () {
    testWidgets('is held, and opens its location once the shell shows', (
      tester,
    ) async {
      final startup = _Startup(const StartupMigrating(null));
      final container = await _pump(
        tester,
        more: [appStartupProvider.overrideWith(() => startup)],
      );
      expect(find.byType(MigrationScreen), findsOneWidget);
      await _link(tester, 'skystreamapp://open/library');
      startup.emit(const StartupReady());
      await tester.pumpAndSettle();
      expect(_location(container), '/library');
    });

    testWidgets('of two, the second wins', (tester) async {
      final startup = _Startup(const StartupMigrating(null));
      final container = await _pump(
        tester,
        more: [appStartupProvider.overrideWith(() => startup)],
      );
      await _link(tester, 'skystreamapp://open/library');
      await _link(tester, 'skystreamapp://open/search');
      startup.emit(const StartupReady());
      await tester.pumpAndSettle();
      expect(_location(container), '/search');
      // Once: the router goes nowhere more of its own.
      _router(container).go('/explore');
      await tester.pumpAndSettle();
      expect(_location(container), '/explore');
    });

    testWidgets('is held while somebody says who they are, also when that is '
        "another one, whose root comes after this one's", (tester) async {
      final startup = _Startup(const StartupAsksWho());
      final link = ColdLink();
      await _pump(
        tester,
        more: [
          appStartupProvider.overrideWith(() => startup),
          coldLinkProvider.overrideWithValue(link),
        ],
      );
      await _link(tester, 'skystreamapp://open/library');
      expect(link.holdsLink, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());

      final container = await _pump(
        tester,
        more: [
          appStartupProvider.overrideWith(() => _Startup(const StartupReady())),
          coldLinkProvider.overrideWithValue(link),
        ],
      );
      await tester.pumpAndSettle();
      expect(_location(container), '/library');
      expect(link.holdsLink, isFalse);
    });

    testWidgets(
      'is held through a storage failure and its Retry, as on the migration screens',
      (tester) async {
        final startup = _Startup(const StartupReady());
        final container = await _pump(
          tester,
          more: [appStartupProvider.overrideWith(() => startup)],
        );
        await tester.pumpAndSettle();
        startup.emit(StartupStorageFailed(StateError('the disk is gone')));
        await tester.pumpAndSettle();
        expect(find.byType(StartupFailureView), findsOneWidget);
        await _link(tester, 'skystreamapp://open/explore');
        startup.emit(const StartupReady());
        await tester.pumpAndSettle();
        expect(_location(container), '/explore');
      },
    );

    testWidgets(
      'with the router mounted, the gate holds nothing and go_router takes the link',
      (tester) async {
        final container = await _pump(tester);
        await tester.pumpAndSettle();
        await _link(tester, 'skystreamapp://open/settings');
        await tester.pumpAndSettle();
        expect(_location(container), '/settings');
      },
    );

    testWidgets(
      'once the shell is back from a screen, the gate holds nothing more',
      (tester) async {
        final startup = _Startup(const StartupMigrating(null));
        final container = await _pump(
          tester,
          more: [appStartupProvider.overrideWith(() => startup)],
        );
        startup.emit(const StartupReady());
        await tester.pumpAndSettle();
        await _link(tester, 'skystreamapp://open/explore');
        await tester.pumpAndSettle();
        expect(_location(container), '/explore', reason: "go_router's at once");
      },
    );

    testWidgets(
      'on a screen that never reaches the shell, the newer library, it is kept and nothing is thrown',
      (tester) async {
        final startup = _Startup(
          StartupStorageNewerVersion(StateError('schema 2')),
        );
        await _pump(
          tester,
          more: [appStartupProvider.overrideWith(() => startup)],
        );
        await _link(tester, 'skystreamapp://open/library');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byType(StartupFailureView), findsOneWidget);
      },
    );
  });

  group('the first launch after the update', () {
    testWidgets(
      'with no link, opens the Default Home Screen tab that the import saved',
      (tester) async {
        final container = await _pump(
          tester,
          prefs: {'v2_import_version': 0},
          importer: (prefs) =>
              _WritingImporter(prefs, {'default_home_screen': '/library'}),
        );
        await tester.pumpAndSettle();
        expect(find.byType(MigrationScreen), findsNothing);
        expect(_location(container), '/library');
      },
    );

    testWidgets(
      "with a held link, opens the link's location, and never the saved tab on the way",
      (tester) async {
        late _WritingImporter importer;
        final container = await _pump(
          tester,
          prefs: {'v2_import_version': 0},
          importer: (prefs) => importer = _WritingImporter(prefs, {
            'default_home_screen': '/library',
          })..hold = Completer<void>(),
        );
        expect(find.byType(MigrationScreen), findsOneWidget);
        // Where the router is asked to go, from here on.
        final provider = _router(container).routeInformationProvider;
        final went = <String>[];
        void note() => went.add(provider.value.uri.toString());
        provider.addListener(note);
        addTearDown(() => provider.removeListener(note));
        await _link(tester, 'skystreamapp://open/search');
        importer.hold!.complete();
        await tester.pumpAndSettle();
        expect(_location(container), '/search');
        expect(went, isNot(contains('/library')));
      },
    );

    testWidgets("with a cold link, keeps the cold link's location", (
      tester,
    ) async {
      tester.platformDispatcher.defaultRouteNameTestValue =
          'skystreamapp://open/explore';
      addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
      final container = await _pump(
        tester,
        prefs: {'v2_import_version': 0},
        importer: (prefs) =>
            _WritingImporter(prefs, {'default_home_screen': '/library'}),
      );
      await tester.pumpAndSettle();
      expect(_location(container), '/explore');
    });

    // The W1 re-review: a cold link was told from the router's location, by
    // comparing it with the tab the router started on, so one to that tab's
    // own path read as no link.
    testWidgets(
      "with a cold link to the starting tab's own path, keeps that tab",
      (tester) async {
        tester.platformDispatcher.defaultRouteNameTestValue =
            'skystreamapp://open/home';
        addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
        final container = await _pump(
          tester,
          prefs: {'v2_import_version': 0},
          importer: (prefs) =>
              _WritingImporter(prefs, {'default_home_screen': '/library'}),
        );
        await tester.pumpAndSettle();
        expect(_location(container), '/home');
      },
    );

    for (final (name, choose) in <(String, void Function(AppStartup))>[
      ('Skip this part', (startup) => unawaited(startup.skipMigration())),
      ('Not now', (startup) => startup.postponeMigration()),
    ]) {
      testWidgets(
        'that failed, $name opens the saved tab too, since the settings it wrote take effect',
        (tester) async {
          final container = await _pump(
            tester,
            prefs: {'v2_import_version': 0},
            importer: (prefs) =>
                _WritingImporter(prefs, {'default_home_screen': '/library'})
                  ..fail = true,
          );
          await tester.pumpAndSettle();
          expect(find.byType(MigrationScreen), findsOneWidget);
          choose(container.read(appStartupProvider.notifier));
          await tester.pumpAndSettle();
          expect(_location(container), '/library');
        },
      );
    }

    for (final bare in ['skystreamapp://open', 'skystreamapp://open/']) {
      testWidgets(
        "the bare link carries no location: the saved tab opens ($bare)",
        (tester) async {
          tester.platformDispatcher.defaultRouteNameTestValue = bare;
          addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
          final container = await _pump(
            tester,
            prefs: {'v2_import_version': 0},
            importer: (prefs) =>
                _WritingImporter(prefs, {'default_home_screen': '/library'}),
          );
          await tester.pumpAndSettle();
          expect(_location(container), '/library');
        },
      );
    }
  });

  // Plan 2J (Ruling 2J-24): a link to a title through the real start-up, which
  // `pumpRouterApp` skips. The router's redirect sends the link to the Default
  // Home Screen tab, and pushes the title over it after that frame. Start-up
  // leaves the router where the link puts it (`_openOnSavedHome`), so the tab
  // is the one the import saved, which the default tab follows as start-up
  // wires it (`defaultHomeFromPrefsProvider`). A link reaches the router at
  // start-up in two ways: as the platform's initial route, and pushed while a
  // start-up screen shows, which the gate holds and replays once the router
  // is mounted.
  group('a link to a title at the first launch after the update', () {
    const link = 'skystreamapp://open/title?kind=stremio&type=movie&id=tt1';

    /// Checks that one title page, for the link's target, is over the shell,
    /// which shows Library, the tab the import saved, and that one Back shows
    /// that tab.
    Future<void> expectOneTitleOverTheSavedTab(
      WidgetTester tester,
      ProviderContainer container,
    ) async {
      expect(find.byType(MigrationScreen), findsNothing);
      expect(_location(container), kTitlePath);
      expect(find.byType(TitleScreen, skipOffstage: false), findsOneWidget);
      expect(
        tester.widget<TitleScreen>(find.byType(TitleScreen)).target,
        const StremioTitle('movie', 'tt1'),
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_location(container), '/library');
      expect(find.byType(TitleScreen, skipOffstage: false), findsNothing);
    }

    testWidgets(
      'held while the import runs, is replayed by the gate onto the default tab, with the title over it',
      (tester) async {
        late _WritingImporter importer;
        final container = await _pump(
          tester,
          prefs: {'v2_import_version': 0},
          importer: (prefs) => importer = _WritingImporter(prefs, {
            'default_home_screen': '/library',
          })..hold = Completer<void>(),
          more: [_defaultHomeFromPrefs],
        );
        expect(find.byType(MigrationScreen), findsOneWidget);
        await _link(tester, link);
        importer.hold!.complete();
        await tester.pumpAndSettle();
        await expectOneTitleOverTheSavedTab(tester, container);
      },
    );

    testWidgets(
      'that starts the app, opens the default tab with the title over it',
      (tester) async {
        tester.platformDispatcher.defaultRouteNameTestValue = link;
        addTearDown(tester.platformDispatcher.clearDefaultRouteNameTestValue);
        final container = await _pump(
          tester,
          prefs: {'v2_import_version': 0},
          importer: (prefs) =>
              _WritingImporter(prefs, {'default_home_screen': '/library'}),
          more: [_defaultHomeFromPrefs],
        );
        await tester.pumpAndSettle();
        await expectOneTitleOverTheSavedTab(tester, container);
      },
    );
  });
}
