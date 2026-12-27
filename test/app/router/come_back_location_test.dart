// Where an app that has started itself again goes on (NP-07-52), read from the
// pages of the real router.
import 'dart:async' show unawaited;

import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart'
    show
        AppDestination,
        LibraryTab,
        MultimediaItem,
        PlayerLaunch,
        ProviderSectionGrid,
        SettingsPage,
        StremioTitle,
        TitleTarget;
import 'package:sky_data/sky_data.dart' show TitleCollection;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/app/router/come_back_location.dart';
import 'package:skystream/app/router/route_extra_codec.dart' show TitlePushed;
import 'package:skystream/app/router/routes.dart' show kPlayerPath;
import 'package:skystream/app/router/title_links.dart' show titleLocation;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/library/application/library_collections.dart'
    show collectionTitlesProvider, libraryCollectionsProvider;

import '../../support/pump_router_app.dart';

const _title = StremioTitle('movie', 'tt1', name: 'Arrival');
const _other = StremioTitle('series', 'tt2', name: 'Dark');

void main() {
  Future<RouterHarness> open(WidgetTester tester, String location) async {
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.desktop,
      location: location,
      overrides: [
        libraryCollectionsProvider.overrideWith(
          (ref) => Stream.value([
            TitleCollection(
              id: 'a b',
              name: 'Weekend',
              count: 0,
              first: const [],
            ),
          ]),
        ),
        collectionTitlesProvider.overrideWith(
          (ref, id) => Stream.value(const []),
        ),
      ],
    );
    await tester.pumpAndSettle();
    return app;
  }

  String? of(RouterHarness app, {TitleTarget? film}) => comeBackLocation(
    app.router.routerDelegate.currentConfiguration,
    film: film,
  )?.toString();

  Future<void> openPage(
    WidgetTester tester,
    Future<void> Function() push,
  ) async {
    unawaited(push());
    await tester.pumpAndSettle();
  }

  Future<void> play(WidgetTester tester, RouterHarness app) async {
    await openPage(
      tester,
      () => app.container
          .read(appNavigatorProvider)
          .openPlayer(
            PlayerLaunch(
              item: MultimediaItem(
                title: 'Clip',
                url: 'u',
                posterUrl: '',
                provider: 'X',
              ),
              videoUrl: 'v',
            ),
          ),
    );
    expect(app.location, kPlayerPath);
  }

  testWidgets('is the tab, without what stood behind its address', (
    tester,
  ) async {
    final app = await open(tester, '/explore');
    expect(of(app), '/explore');
    app.router.go('/library?token=made-up');
    await tester.pumpAndSettle();
    expect(of(app), '/library');
  });

  testWidgets('is the page of Settings', (tester) async {
    final app = await open(tester, '/settings/app/developer');
    expect(of(app), '/settings/app/developer');
  });

  testWidgets('is the collection, and for a grid its tab', (tester) async {
    final app = await open(tester, '/library');
    final navigator = app.container.read(appNavigatorProvider);
    await openPage(tester, () => navigator.openCollection('a b'));
    expect(of(app), '/library/collection/a%20b');

    navigator.goTab(AppDestination.home);
    await tester.pumpAndSettle();
    await openPage(
      tester,
      () => navigator.openGrid(const ProviderSectionGrid('made-up', 'top')),
    );
    expect(app.location, isNot('/home'), reason: 'the grid is open');
    expect(of(app), '/home');
  });

  testWidgets('is the title, also from under Settings and Library', (
    tester,
  ) async {
    final app = await open(tester, '/explore');
    final navigator = app.container.read(appNavigatorProvider);
    await openPage(tester, () => navigator.openTitle(_title));
    expect(of(app), titleLocation(_title));

    navigator.openSettings(SettingsPage.network);
    await tester.pumpAndSettle();
    expect(of(app), titleLocation(_title));
    app.router.pop();
    await tester.pumpAndSettle();
    navigator.openLibrary(LibraryTab.downloads);
    await tester.pumpAndSettle();
    expect(of(app), titleLocation(_title));
    app.router.pop();
    await tester.pumpAndSettle();

    await openPage(tester, () => navigator.openTitle(_other));
    expect(of(app), titleLocation(_other), reason: 'the one on top');
  });

  testWidgets('is never the player, but the title that it plays', (
    tester,
  ) async {
    final app = await open(tester, '/library');
    await play(tester, app);
    expect(of(app), '/library');
    expect(of(app, film: _other), titleLocation(_other));
    app.router.pop();
    await tester.pumpAndSettle();

    // From its own page the film's title is that page, as it was opened.
    final navigator = app.container.read(appNavigatorProvider);
    await openPage(tester, () => navigator.openTitle(_title));
    await play(tester, app);
    expect(of(app, film: _other), titleLocation(_title));
  });

  testWidgets('of a title holds nothing that its address had beside it', (
    tester,
  ) async {
    final app = await open(tester, '/home');
    unawaited(
      app.router.push(
        '${titleLocation(_title)}&token=made-up',
        // Without it the router itself makes the address anew.
        extra: const TitlePushed(),
      ),
    );
    await tester.pumpAndSettle();
    expect(app.router.state.uri.queryParameters, contains('token'));
    expect(of(app), titleLocation(_title));
  });
}
