// Library over a title page (line 8 of titles' list for 3.0): `openLibrary` lays
// it over the title, which stays alive below, and Back gives it back. The Library
// tab, with the tab it is on and what is ticked there, is nobody's business there.
//
// What the title itself hears on the return is test/features/title's.

// Library's tab and its ticks can lie in a scope of their own, over a title. These
// tests read the app's own.
// ignore_for_file: riverpod_lint/provider_dependencies

import 'dart:async' show unawaited;

import 'package:flutter/gestures.dart' show PointerDeviceKind, kBackMouseButton;
import 'package:flutter/services.dart'
    show JSONMethodCodec, LogicalKeyboardKey, MethodCall;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfPageHeader, NfTabs;
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, findStop, focusedStopId, press;
import 'package:skystream/app/router/library_links.dart'
    show kLibraryOverTitlePath;
import 'package:skystream/app/router/routes.dart' show kTitlePath;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/extensions/title_service.dart'
    show titleServiceProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/library/presentation/downloads_bar.dart'
    show DownloadsBar;
import 'package:skystream/features/library/presentation/downloads_host.dart'
    show downloadStopOf;
import 'package:skystream/features/title/title.dart' show TitleScreen;

import '../../features/library/support/downloads.dart' show everyState;
import '../../features/library/support/downloads_page.dart';
import '../../features/library/support/library_harness.dart' show pumpLibrary;
import '../../features/title/support/title_fakes.dart' show FakeTitleService;
import '../../support/library_page.dart' show tapLibraryTab;
import '../../support/player_probe.dart';
import '../../support/pump_router_app.dart';

const _phone = FormFactorPreset.phonePortrait;
const _desktop = FormFactorPreset.desktop;
const _tv = FormFactorPreset.tv;

const _title = StremioTitle('movie', 'tt1', name: 'Arrival');

final _titlePage = find.byType(TitleScreen, skipOffstage: false);

/// Opens [title] over whatever shows.
Future<void> _openTitle(
  WidgetTester tester,
  RouterHarness app, [
  StremioTitle title = _title,
]) async {
  unawaited(app.container.read(appNavigatorProvider).openTitle(title));
  await tester.pumpAndSettle();
  expect(app.location, kTitlePath);
}

Future<void> _openLibrary(
  WidgetTester tester,
  RouterHarness app, [
  LibraryTab tab = LibraryTab.downloads,
]) async {
  app.container.read(appNavigatorProvider).openLibrary(tab);
  await tester.pumpAndSettle();
}

/// Where the router is, and the tab that the Library on top has open.
(String, String) _shown(WidgetTester tester, RouterHarness app) =>
    (app.location, tester.widget<NfTabs>(find.byType(NfTabs)).selected);

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// Sends [uri] to the app as the platform does.
Future<void> _link(WidgetTester tester, String uri) async {
  await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
    'flutter/navigation',
    const JSONMethodCodec().encodeMethodCall(
      MethodCall('pushRouteInformation', {'location': uri, 'state': null}),
    ),
    (_) {},
  );
  await tester.pumpAndSettle();
}

/// Every way back, by its name, with where it is tried.
final _backs =
    <
      (
        String,
        FormFactorPreset,
        TargetPlatform,
        Future<void> Function(WidgetTester),
      )
    >[
      ("the system's", _phone, TargetPlatform.android, _back),
      ("a remote's", _tv, TargetPlatform.android, _back),
      (
        "iOS' swipe from the edge",
        _phone,
        TargetPlatform.iOS,
        (tester) => tester.dragFrom(const Offset(4, 300), const Offset(300, 0)),
      ),
      (
        'Esc',
        _desktop,
        TargetPlatform.linux,
        (tester) => tester.sendKeyEvent(LogicalKeyboardKey.escape),
      ),
      (
        "the mouse's button",
        _desktop,
        TargetPlatform.macOS,
        (tester) async {
          final button = await tester.startGesture(
            const Offset(700, 450),
            kind: PointerDeviceKind.mouse,
            buttons: kBackMouseButton,
          );
          await button.up();
        },
      ),
      for (final preset in [_phone, _desktop])
        (
          "the page's own",
          preset,
          TargetPlatform.android,
          (tester) => tester.tap(findStop('library-back')),
        ),
    ];

void main() {
  for (final (name, preset, platform, back) in _backs) {
    testWidgets(
      'it opens on its tab, and Back gives the same title back: $name, '
      '${preset.name}',
      (tester) async {
        final titles = FakeTitleService();
        final app = await pumpRouterApp(
          tester,
          preset: preset,
          location: '/library',
          overrides: [titleServiceProvider.overrideWithValue(titles)],
        );
        await _openTitle(tester, app);
        final title = tester.state(_titlePage);
        final loads = titles.loads.length;

        await _openLibrary(tester, app, LibraryTab.bookmarks);
        expect(_shown(tester, app), (kLibraryOverTitlePath, 'bookmarks'));
        expect(tester.state(_titlePage), same(title), reason: 'it stays');
        expect(
          find.byType(AppShell, skipOffstage: false),
          findsOneWidget,
          reason: 'the shell never comes a second time',
        );

        await back(tester);
        await tester.pumpAndSettle();
        expect(app.location, kTitlePath);
        expect(tester.state(find.byType(TitleScreen)), same(title));
        expect(titles.loads, hasLength(loads), reason: 'nothing is asked anew');
      },
      variant: TargetPlatformVariant.only(platform),
    );
  }

  testWidgets('the Library tab stays on the tab it was left on', (
    tester,
  ) async {
    final page = await pumpLibrary(tester, real: true);
    final app = page.app;
    await tapLibraryTab(tester, LibraryTab.history);
    await _openTitle(tester, app);
    await _openLibrary(tester, app);
    expect(_shown(tester, app), (kLibraryOverTitlePath, 'downloads'));

    await tapLibraryTab(tester, LibraryTab.bookmarks);
    expect(_shown(tester, app), (kLibraryOverTitlePath, 'bookmarks'));
    await _back(tester);
    await _back(tester);
    expect(_shown(tester, app), ('/library', 'history'));
  });

  testWidgets('what is ticked in it is ticked there alone, and Back ends that '
      'first', (tester) async {
    final page = await openDownloads(tester, films(3));
    final app = page.app;
    await _openTitle(tester, app);
    await _openLibrary(tester, app, LibraryTab.bookmarks);
    await tapLibraryTab(tester, LibraryTab.downloads);
    await tester.tap(findStop(DownloadsBar.selectStop));
    await tester.pumpAndSettle();
    await tester.tap(findStop(downloadStopOf('task:f1')));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    expect(
      find.text('1 selected', skipOffstage: false),
      findsOneWidget,
      reason: 'the tab below has nothing ticked',
    );

    // A phone that is turned has another bar at its top, which builds the page
    // anew.
    addTearDown(tester.view.resetViewPadding);
    tester.view
      ..physicalSize = tester.view.physicalSize.flipped
      ..viewPadding = const FakeViewPadding(left: 40);
    await tester.pumpAndSettle();
    expect(_shown(tester, app), (kLibraryOverTitlePath, 'downloads'));
    expect(find.text('1 selected'), findsOneWidget);

    await _back(tester);
    expect(find.text('1 selected'), findsNothing);
    expect(app.location, kLibraryOverTitlePath);
    await _back(tester);
    expect(app.location, kTitlePath);
  });

  testWidgets(
    'a title that is opened in it, and Library from there, are each a '
    'step for Back',
    (tester) async {
      final app = await pumpRouterApp(tester);
      await _openTitle(tester, app);
      await _openLibrary(tester, app);
      await _openTitle(
        tester,
        app,
        const StremioTitle('movie', 'tt2', name: 'Sicario'),
      );
      await _openLibrary(tester, app, LibraryTab.history);
      expect(_shown(tester, app), (kLibraryOverTitlePath, 'history'));
      await _back(tester);
      expect(app.location, kTitlePath);
      await _back(tester);
      expect(_shown(tester, app), (kLibraryOverTitlePath, 'downloads'));
      await _back(tester);
      expect(app.location, kTitlePath);
      await _back(tester);
      expect(app.location, '/home');
    },
  );

  testWidgets('under the player nothing is kept: Library is its tab', (
    tester,
  ) async {
    final app = await pumpRouterApp(tester);
    await _openTitle(tester, app);
    unawaited(
      app.container
          .read(appNavigatorProvider)
          .openPlayer(
            PlayerLaunch(
              item: MultimediaItem(title: 'Clip', url: 'u', posterUrl: ''),
              videoUrl: 'u',
            ),
          ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(PlayerProbe), findsOneWidget);
    await _openLibrary(tester, app, LibraryTab.bookmarks);
    expect(_shown(tester, app), ('/library', 'bookmarks'));
    expect(_titlePage, findsNothing);
  });

  testWidgets('a link to it goes to the same tab in the Library tab', (
    tester,
  ) async {
    final app = await pumpRouterApp(tester);
    for (final (query, tab) in [
      ('?tab=bookmarks', 'bookmarks'),
      ('?tab=nothing', 'bookmarks'),
      ('', 'bookmarks'),
      ('?tab=history', 'history'),
    ]) {
      app.router.go('/home');
      await tester.pumpAndSettle();
      await _link(tester, 'skystreamapp://open$kLibraryOverTitlePath$query');
      expect(_shown(tester, app), ('/library', tab), reason: query);
    }
  });

  testWidgets('a link to a collection there goes to the Library tab, which it '
      'leaves for nothing when there is none', (tester) async {
    final app = await pumpRouterApp(tester);
    await _link(
      tester,
      'skystreamapp://open$kLibraryOverTitlePath/collection/nobody',
    );
    expect(app.location, '/library');
  });

  testWidgets('it comes back after the system has stopped the app, with the '
      'title below', (tester) async {
    final app = await pumpRouterApp(tester);
    await _openTitle(tester, app);
    await _openLibrary(tester, app, LibraryTab.history);
    await tester.restartAndRestore();
    await tester.pumpAndSettle();
    expect(_shown(tester, app), (kLibraryOverTitlePath, 'history'));
    await _back(tester);
    expect(app.location, kTitlePath);
    await _back(tester);
    expect(app.location, '/home');
  });

  testWidgets('a TV has no Back in it, and starts on its first row', (
    tester,
  ) async {
    final page = await openDownloads(
      tester,
      everyState(),
      preset: _tv,
      disk: diskOfEveryState(),
    );
    await _openTitle(tester, page.app);
    await _openLibrary(tester, page.app);
    expect(find.byType(NfPageHeader), findsNothing);
    expect(findStop('library-back'), findsNothing);
    expect(page.focusedRow, page.rows.first);
    await press(tester, 'U');
    expect(focusedStopId(), startsWith('${DownloadsBar.id}.'));
    await press(tester, 'U');
    expect(focusedStopId(), 'library-tabs.downloads');
  });

  testWidgets('a keyboard goes up from the tabs to its Back', (tester) async {
    final app = await pumpRouterApp(tester, preset: _desktop);
    await _openTitle(tester, app);
    await _openLibrary(tester, app);
    // The first key shows where the focus is.
    await press(tester, 'D');
    await press(tester, 'U');
    await press(tester, 'U');
    expect(focusedStopId(), 'library-back');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(app.location, kTitlePath);
  });
}
