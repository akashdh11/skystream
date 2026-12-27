// Task 1E-7: the app navigator on go_router. A tab is chosen as a tap on it
// chooses it (another tab comes back with its stack, the current tab goes back
// to its root), and the player is pushed with its launch and awaited until it
// pops. Plan 2J adds Settings' pages, gone to; a title is title_route_test's.
// Plan 3B adds a title's auto-play, which rides the push's marker (Ruling 3B-6);
// a grid is grid_route_test's.
import 'dart:async' show StreamController, unawaited;

import 'package:flutter/widgets.dart' show ModalRoute;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart' show GoRouterState;
import 'package:nightfall/nightfall.dart' show NfForm;
import 'package:sky_core/sky_core.dart';
import 'package:sky_data/sky_data.dart' show TitleCollection;
import 'package:skystream/app/router/route_extra_codec.dart' show TitlePushed;
import 'package:skystream/app/router/routes.dart';
import 'package:skystream/app/router/settings_location.dart'
    show kSettingsOverTitlePath;
import 'package:skystream/app/router/title_links.dart' show titleLocation;
import 'package:skystream/app/shell/app_shell.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/explore/explore.dart' show ExploreSearchPage;
import 'package:skystream/features/library/application/library_collections.dart'
    show collectionTitlesProvider, libraryCollectionsProvider;
import 'package:skystream/features/library/library.dart' show CollectionPage;
import 'package:skystream/features/extensions/extensions.dart'
    show ExtensionHubPage, StremioPage;
import 'package:skystream/features/settings/settings.dart'
    show SettingsPlacePage, SettingsScreen;
import 'package:skystream/features/title/title.dart' show TitleScreen;

import '../../support/player_probe.dart';
import '../../support/pump_router_app.dart';
import '../../support/settings_stops.dart';

/// What the player is opened with.
PlayerLaunch _launch() => PlayerLaunch(
  item: MultimediaItem(title: 'Clip', url: 'u', posterUrl: ''),
  videoUrl: 'u',
);

/// A title with an optional, so that its location has more than one key.
const _title = StremioTitle('series', 'tt2', name: 'Severance');

/// The marker [TitlePushed] whose auto-play is [autoPlay].
Matcher _pushed({required bool autoPlay}) =>
    isA<TitlePushed>().having((m) => m.autoPlay, 'autoPlay', autoPlay);

void main() {
  testWidgets(
    'goTab restores another tab\'s stack and sends the current tab to its root',
    (tester) async {
      final app = await pumpRouterApp(tester, location: settingsPage);
      final nav = app.container.read(appNavigatorProvider);
      nav.goTab(AppDestination.home);
      await tester.pumpAndSettle();
      expect(app.location, '/home');
      nav.goTab(AppDestination.settings);
      await tester.pumpAndSettle();
      expect(app.location, settingsPage);
      nav.goTab(AppDestination.settings);
      await tester.pumpAndSettle();
      expect(app.location, '/settings');
    },
  );
  testWidgets(
    'openPlayer pushes the player with its launch and completes when it pops',
    (tester) async {
      final app = await pumpRouterApp(tester);
      final launch = _launch();
      var done = false;
      unawaited(
        app.container
            .read(appNavigatorProvider)
            .openPlayer(launch)
            .then((_) => done = true),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<PlayerProbe>(find.byType(PlayerProbe)).launch,
        same(launch),
      );
      expect(done, isFalse);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(done, isTrue);
      expect(app.location, '/home');
    },
  );

  // The doc of `openPlayer` says so, on go_router's `push` semantics: only a pop
  // of the pushed route completes the future (e11 of the final wave).
  testWidgets(
    'openPlayer\'s future stays pending when a go removes the player, '
    'and the next player completes as before',
    (tester) async {
      final app = await pumpRouterApp(tester);
      final navigator = app.container.read(appNavigatorProvider);
      final launch = _launch();
      var removed = false;
      var popped = false;
      unawaited(navigator.openPlayer(launch).then((_) => removed = true));
      await tester.pumpAndSettle();
      expect(app.location, kPlayerPath);
      app.router.go('/library');
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 2));
      expect(app.location, '/library');
      expect(
        removed,
        isFalse,
        reason: 'removed by a go: no pop, no completion',
      );
      unawaited(navigator.openPlayer(launch).then((_) => popped = true));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect((popped, removed), (true, false));
    },
  );

  // Plan 2J (Ruling 2J-3, changed on 27 December 2026): a Settings page takes no
  // parameter, so it is gone to (1E Ruling 40), and from a title page it opens
  // over that, which stays.
  testWidgets('openSettings(root) goes to /settings from another tab, and '
      'opens over a title page, which stays', (tester) async {
    final app = await pumpRouterApp(tester, location: '/library');
    final nav = app.container.read(appNavigatorProvider);
    nav.openSettings(SettingsPage.root);
    await tester.pumpAndSettle();
    expect(app.location, '/settings');
    expect(find.byType(SettingsScreen), findsOneWidget);
    nav.goTab(AppDestination.library);
    await tester.pumpAndSettle();
    var closed = false;
    unawaited(
      nav
          .openTitle(const StremioTitle('movie', 'tt1'))
          .then((_) => closed = true),
    );
    await tester.pumpAndSettle();
    expect(app.location, kTitlePath);
    nav.openSettings(SettingsPage.root);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(app.location, kSettingsOverTitlePath);
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.byType(TitleScreen, skipOffstage: false), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(app.location, kTitlePath);
    expect(closed, isFalse, reason: 'the page went, and not the title');
    // A link to the tab drops what is over the shell, as ever.
    app.router.go('/settings');
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(app.location, '/settings');
    expect(find.byType(TitleScreen, skipOffstage: false), findsNothing);
    expect(
      closed,
      isFalse,
      reason: 'removed by a go: no pop, so openTitle has not completed',
    );
  });

  // Plan 3B (Ruling 3B-7), plan 6A (contract 3): the pages take no parameter, so
  // they are gone to, and a `go` to one builds the Settings branch's stack under
  // it: Back climbs to Settings.
  testWidgets('openSettings shows the page it names from any tab, and Back '
      'climbs to Settings', (tester) async {
    final app = await pumpRouterApp(tester);
    final nav = app.container.read(appNavigatorProvider);
    for (final page in SettingsPage.values) {
      final system = switch (page) {
        // Settings' list is where the four systems stand.
        SettingsPage.root ||
        SettingsPage.extensions ||
        SettingsPage.profiles ||
        SettingsPage.accounts ||
        SettingsPage.accountsDebrid ||
        SettingsPage.backup ||
        SettingsPage.remote ||
        SettingsPage.integrations ||
        SettingsPage.network => null,
        SettingsPage.skystream ||
        SettingsPage.addRepository => ExtensionSystem.skystream,
        SettingsPage.cloudstream => ExtensionSystem.cloudstream,
        SettingsPage.nuvio => ExtensionSystem.nuvio,
        SettingsPage.stremio ||
        SettingsPage.stremioDiscover => ExtensionSystem.stremio,
      };
      for (final tab in AppDestination.values) {
        final reason = '${page.name} from ${tab.name}';
        nav.goTab(tab);
        await tester.pumpAndSettle();
        nav.openSettings(page);
        await tester.pumpAndSettle();
        // The form stands over its page.
        final isForm = page == SettingsPage.addRepository;
        expect(
          find.byType(NfForm),
          isForm ? findsOneWidget : findsNothing,
          reason: reason,
        );
        if (isForm) {
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
          expect(find.byType(NfForm), findsNothing, reason: reason);
        }
        if (system != null) {
          expect(app.location, '/settings/${system.name}', reason: reason);
          expect(
            // The page without a hub is only Stremio's.
            system == ExtensionSystem.stremio
                ? (find.byType(StremioPage).evaluate().isEmpty ? null : system)
                : tester
                      .widget<ExtensionHubPage>(find.byType(ExtensionHubPage))
                      .hub
                      .system,
            system,
            reason: reason,
          );
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
        if (const {
          SettingsPage.profiles,
          SettingsPage.accounts,
          SettingsPage.accountsDebrid,
          SettingsPage.backup,
          SettingsPage.remote,
          SettingsPage.integrations,
          SettingsPage.network,
        }.contains(page)) {
          final place = page == SettingsPage.accountsDebrid
              ? SettingsPage.accounts
              : page;
          expect(app.location, '/settings/${place.name}', reason: reason);
          final row = switch (page) {
            SettingsPage.profiles => 'Add profile',
            SettingsPage.accounts => 'OpenSubtitles',
            SettingsPage.accountsDebrid => 'Real-Debrid, AllDebrid, TorBox',
            SettingsPage.backup => 'Save a backup',
            SettingsPage.remote => 'Type an address',
            SettingsPage.integrations => 'IntroDB',
            _ => 'DNS over HTTPS',
          };
          expect(find.text(row), findsOneWidget, reason: reason);
          await tester.binding.handlePopRoute();
          await tester.pumpAndSettle();
        }
        expect(app.location, '/settings', reason: reason);
        expect(find.byType(SettingsScreen), findsOneWidget, reason: reason);
        for (final page in [ExtensionHubPage, StremioPage]) {
          expect(
            find.byType(page, skipOffstage: false),
            findsNothing,
            reason: reason,
          );
        }
      }
    }
  });

  // Plan 3B (Ruling 3B-6): a title opened to play at once carries the flag in
  // its push's marker, which Phase 4's page reads from its extra.
  testWidgets(
    'openTitle with autoPlay pushes the title with TitlePushed(autoPlay: '
    'true), and without it false',
    (tester) async {
      final app = await pumpRouterApp(tester);
      final nav = app.container.read(appNavigatorProvider);
      for (final (asked, autoPlay) in [
        (true, true),
        (false, false),
        (null, false),
      ]) {
        final reason = 'asked: $asked';
        unawaited(
          asked == null
              ? nav.openTitle(_title)
              : nav.openTitle(_title, autoPlay: asked),
        );
        await tester.pumpAndSettle();
        expect(app.location, kTitlePath, reason: reason);
        expect(
          app.router.state.extra,
          _pushed(autoPlay: autoPlay),
          reason: reason,
        );
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(app.location, '/home', reason: reason);
      }
    },
  );

  // Ruling 3B-33, M5: the location names the title and nothing else, so a
  // restored page, rebuilt from its location, cannot find the flag there.
  testWidgets(
    'openTitle pushes the title at titleLocation(target): the flag rides the '
    'marker and never the location',
    (tester) async {
      final app = await pumpRouterApp(tester);
      final nav = app.container.read(appNavigatorProvider);
      for (final autoPlay in [true, false]) {
        unawaited(nav.openTitle(_title, autoPlay: autoPlay));
        await tester.pumpAndSettle();
        final state = app.router.state;
        expect(
          state.uri.toString(),
          titleLocation(_title),
          reason: '$autoPlay',
        );
        expect(
          state.uri.queryParameters,
          _title.toQuery(),
          reason: '$autoPlay',
        );
        expect(state.extra, _pushed(autoPlay: autoPlay), reason: '$autoPlay');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
    },
  );

  // Ruling 3B-33, M5: end to end. The saved state drops the flag, so the page
  // that comes back with the app shows the title and never plays it.
  testWidgets(
    'a title opened with autoPlay, restored by restartAndRestore, has a '
    'TitlePushed whose autoPlay is false',
    (tester) async {
      final app = await pumpRouterApp(tester, location: '/library');
      unawaited(
        app.container
            .read(appNavigatorProvider)
            .openTitle(_title, autoPlay: true),
      );
      await tester.pumpAndSettle();
      expect(app.router.state.extra, _pushed(autoPlay: true));
      await tester.restartAndRestore(); // a new container and a new router
      await tester.pumpAndSettle();
      expect(app.location, kTitlePath);
      expect(app.router.state.uri.toString(), titleLocation(_title));
      expect(app.router.state.extra, _pushed(autoPlay: false));
      final page = tester.element(find.byType(TitleScreen));
      expect(
        tester.widget<TitleScreen>(find.byType(TitleScreen)).target,
        _title,
      );
      expect(GoRouterState.of(page).extra, _pushed(autoPlay: false));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(app.location, '/library');
    },
  );

  // Plan 3S, Task 3S-11 (decision 26).
  testWidgets(
    "openExploreSearch pushes Explore's search on Explore, once, with "
    'nothing in its location, and Back returns to Explore',
    (tester) async {
      final app = await pumpRouterApp(tester, location: '/explore');
      await tester.pumpAndSettle();
      final nav = app.container.read(appNavigatorProvider);
      // A second press a frame after the first, before the page has come in.
      unawaited(nav.openExploreSearch());
      await tester.pump();
      unawaited(nav.openExploreSearch());
      await tester.pumpAndSettle();
      expect(app.location, '/explore/search');
      expect(app.router.state.uri.toString(), '/explore/search');
      expect(find.byType(ExploreSearchPage), findsOneWidget);

      // The tab keeps it across a switch, and nowhere else is it pushed.
      nav.goTab(AppDestination.library);
      await tester.pumpAndSettle();
      unawaited(nav.openExploreSearch());
      await tester.pumpAndSettle();
      expect(app.location, '/library');
      nav.goTab(AppDestination.explore);
      await tester.pumpAndSettle();
      expect(app.location, '/explore/search');

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(app.location, '/explore');
      expect(app.exits, 0);
      // It can be opened again.
      unawaited(nav.openExploreSearch());
      await tester.pumpAndSettle();
      expect(app.location, '/explore/search');
    },
  );

  testWidgets('openCollection pushes its page on Library, once, and nowhere '
      'else', (tester) async {
    final collections = StreamController<List<TitleCollection>>();
    addTearDown(collections.close);
    collections.add([
      TitleCollection(id: 'a b/c', name: 'Weekend', count: 0, first: const []),
    ]);
    final app = await pumpRouterApp(
      tester,
      location: '/library',
      overrides: [
        libraryCollectionsProvider.overrideWith((ref) => collections.stream),
        collectionTitlesProvider.overrideWith(
          (ref, id) => Stream.value(const []),
        ),
      ],
    );
    await tester.pumpAndSettle();
    final nav = app.container.read(appNavigatorProvider);
    unawaited(nav.openCollection('a b/c'));
    await tester.pumpAndSettle();
    unawaited(nav.openCollection('other'));
    await tester.pumpAndSettle();
    expect(app.router.state.uri.toString(), '/library/collection/a%20b%2Fc');
    expect(
      tester.widget<CollectionPage>(find.byType(CollectionPage)).id,
      'a b/c',
    );
    // Once there is none of that id, the page leaves.
    collections.add(const []);
    await tester.pumpAndSettle();
    expect(app.location, '/library');
    nav.goTab(AppDestination.explore);
    await tester.pumpAndSettle();
    unawaited(nav.openCollection('other'));
    await tester.pumpAndSettle();
    expect(app.location, '/explore');
  });

  testWidgets('the player opens over the shell, and closing it returns to the '
      'page that opened it', (tester) async {
    final app = await pumpRouterApp(tester, location: settingsPage);
    final shellRoute = ModalRoute.of(tester.element(find.byType(AppShell)));
    final launch = _launch();
    unawaited(app.container.read(appNavigatorProvider).openPlayer(launch));
    await tester.pumpAndSettle();
    expect(app.location, kPlayerPath);
    expect(
      find.byType(AppShell, skipOffstage: false),
      findsOneWidget,
      reason: 'the shell stays under the player, as a push leaves it',
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(app.location, settingsPage);
    expect(find.byType(SettingsPlacePage), findsOneWidget);
    expect(
      ModalRoute.of(tester.element(find.byType(AppShell))),
      same(shellRoute),
      reason: 'the shell was never replaced',
    );
  });
}
