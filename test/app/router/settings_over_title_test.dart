// Settings over a title page (line 2 of the 3.0.1 list): `openSettings` lays a
// page of it over the title, which stays alive below, and Back closes it. Every
// way from there opens over it, and Back takes one step at a time. The Settings
// tab, with its place, its note and its stops, is nobody's business there.
//
// In which window which page is asked for is ways_into_settings_test.dart's, and
// what the title itself hears on the return is test/features/title's.
import 'dart:async' show unawaited;
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show PointerDeviceKind, kBackMouseButton;
import 'package:flutter/services.dart'
    show JSONMethodCodec, LogicalKeyboardKey, MethodCall, SystemChannels;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusMemory,
        NfAlert,
        NfAlertAction,
        NfForm,
        NfInteractive,
        NfMenuRow,
        NfPageHeader,
        NfRow,
        showNfAlert;
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart'
    show
        CatalogFaultCode,
        CatalogUnreachable,
        ShelfView,
        StremioStreamsGap,
        StremioStreamsProgress;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/app/router/route_extra_codec.dart'
    show SettingsPushed;
import 'package:skystream/app/router/routes.dart' show kPlayerPath, kTitlePath;
import 'package:skystream/app/router/settings_location.dart'
    show settingsPlaceIn;
import 'package:skystream/app/settings/settings_tree_provider.dart'
    show settingsNoteProvider;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle, titleServiceProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/common/settings/settings.dart' show SettingsPlace;
import 'package:skystream/common/sources/source_list.dart' show SourceList;
import 'package:skystream/features/extensions/domain/fault_way.dart'
    show githubFileServer;
import 'package:skystream/features/extensions/extensions.dart'
    show ExtensionHubPage, RepositoryPage, StremioPage;
import 'package:skystream/features/settings/presentation/settings_page_view.dart'
    show SettingsPageView;
import 'package:skystream/features/settings/presentation/settings_panes.dart'
    show SettingsPanes;
import 'package:skystream/features/settings/settings.dart'
    show SettingsPlacePage, SettingsScreen;
import 'package:skystream/features/title/title.dart' show TitleScreen;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../features/extensions/domain/support/hub_shelf.dart';
import '../../features/extensions/support/extension_page_fakes.dart';
import '../../features/extensions/support/hub_fakes.dart' show HubStage;
import '../../features/extensions/support/hub_pump.dart' show hubStop, rowStop;
import '../../features/title/support/sources_fakes.dart';
import '../../features/title/support/title_fakes.dart'
    show FakeTitleService, titleOverrides;
import '../../support/link_reports.dart';
import '../../support/player_probe.dart';
import '../../support/pump_router_app.dart';
import '../../support/settings_stops.dart';
import '../support/test_preferences.dart';

final _l10n = AppLocalizationsEn();

/// Where a page of Settings over a title is.
const _over = '/title-settings';

const _phone = FormFactorPreset.phonePortrait;
const _desktop = FormFactorPreset.desktop;
const _tablet = FormFactorPreset.tabletLandscape;
const _tv = FormFactorPreset.tv;

/// Windows with room for the two halves of an extension page, and for one.
const _wide = Size(1440, 900), _narrow = Size(600, 900);

const _title = StremioTitle('movie', 'tt1', name: 'Arrival');

/// The stop of the first row in the list of [page] that can be pressed.
String? _firstStopIn(Finder page) {
  final rows = find
      .descendant(
        of: find.descendant(of: page, matching: find.byType(Scrollable)),
        matching: find.byType(NfInteractive),
      )
      .hitTestable();
  final found = [
    for (final element in rows.evaluate())
      (
        stop: (element.widget as NfInteractive).stopId,
        top: (element.renderObject! as RenderBox).localToGlobal(Offset.zero).dy,
      ),
  ]..sort((a, b) => a.top.compareTo(b.top));
  return found.firstOrNull?.stop;
}

final _titlePage = find.byType(TitleScreen, skipOffstage: false);

/// Three repositories, the first with an installed extension.
ShelfView _shelf({int count = 3}) => shelfOf(
  installed: [installedOf('a0', from: 'r0')],
  repositories: [
    for (var i = 0; i < count; i++)
      repositoryOf(
        'r$i',
        checkedAt: DateTime.now(),
        items: [for (var j = 0; j < 40; j++) itemOf(i == 0 ? 'a$j' : 'r$i-$j')],
      ),
  ],
);

String _token(int at) => tokenOf('r$at');

DeviceFacts _facts({bool isTv = false}) => DeviceFacts(
  isTv: isTv,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 4000,
);

/// The app with [_title] open over [under].
Future<RouterHarness> _pump(
  WidgetTester tester, {
  FormFactorPreset preset = _phone,
  String under = '/library',
  List<Override>? overrides,
}) async {
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    location: under,
    overrides: overrides ?? pageOverrides(shelf: _shelf()),
  );
  unawaited(app.container.read(appNavigatorProvider).openTitle(_title));
  await tester.pumpAndSettle();
  expect(app.location, kTitlePath);
  return app;
}

/// The app with the page of [loaded] open, whose load is the test's to answer,
/// and whose sources are asked through [calls]. With [autoPlay] a card opened it
/// to play.
Future<(RouterHarness, FakeTitleService)> _pumpLoaded(
  WidgetTester tester,
  LoadedTitle loaded,
  FakeSourcesCalls calls, {
  FormFactorPreset preset = _phone,
  bool autoPlay = false,
}) async {
  final titles = FakeTitleService();
  final (:target, :view) = targetOf(loaded);
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    location: '/library',
    overrides: [
      ...pageOverrides(shelf: _shelf()),
      ...titleOverrides(
        service: titles,
        views: Stream.value(view),
        decision: null,
      ),
      ...sourcesOverrides(calls),
      ...debridOverrides(debridOff, FakeDebridService()),
    ],
  );
  unawaited(
    app.container
        .read(appNavigatorProvider)
        .openTitle(target, autoPlay: autoPlay),
  );
  // It turns while it loads.
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  expect(titles.loads, hasLength(1));
  return (app, titles);
}

Future<void> _ask(
  WidgetTester tester,
  RouterHarness app,
  SettingsPage page,
) async {
  app.container.read(appNavigatorProvider).openSettings(page);
  await tester.pumpAndSettle();
}

/// The place of the page over the title, `list` for the list, and where the
/// router is when that is elsewhere.
String _placeOf(RouterHarness app) {
  final uri = app.router.state.uri;
  if (app.location != _over) return app.location;
  return uri.queryParameters['at'] ?? 'list';
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

Future<void> _resize(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  await tester.pumpAndSettle();
}

/// Where the app is, and where Back leads from there, down to the title.
Future<String> _wayBack(WidgetTester tester, RouterHarness app) async {
  final places = [_placeOf(app)];
  while (places.last != kTitlePath && places.length < 6) {
    await _back(tester);
    places.add(_placeOf(app));
  }
  return places.join(' > ');
}

/// A question over whatever page is open.
void _askSomething(WidgetTester tester) => unawaited(
  showNfAlert<void>(
    tester.element(find.byType(RepositoryPage)),
    builder: (_) => NfAlert(
      title: 'Sure?',
      actions: [NfAlertAction(id: 'no', label: 'No', onPressed: () {})],
    ),
  ),
);

/// The tab that lies under the title, and where it is.
String _under(RouterHarness app) =>
    '${app.router.routerDelegate.currentConfiguration.uri}';

Future<void> _gesture(
  WidgetTester tester,
  String method, [
  double progress = 0,
]) => tester.binding.defaultBinaryMessenger.handlePlatformMessage(
  SystemChannels.backGesture.name,
  SystemChannels.backGesture.codec.encodeMethodCall(
    MethodCall(
      method,
      method == 'commitBackGesture'
          ? null
          : {
              'touchOffset': [5.0, 300.0],
              'progress': progress,
              'swipeEdge': 0,
            },
    ),
  ),
  (_) {},
);

/// Every way back, by its name, with where it is tried.
final _backs = <(String, FormFactorPreset, TargetPlatform, _Way)>[
  ("the system's", _phone, TargetPlatform.android, _back),
  ("a remote's", _tv, TargetPlatform.android, _back),
  (
    "Android's gesture, with its preview",
    _phone,
    TargetPlatform.android,
    (tester) async {
      await _gesture(tester, 'startBackGesture');
      await tester.pump();
      await _gesture(tester, 'updateBackGestureProgress', .5);
      await tester.pump();
      // What it goes back to shows beside it.
      expect(
        find.byType(SettingsPageView).evaluate().length +
            find.byType(TitleScreen).evaluate().length +
            find.byType(SettingsScreen).evaluate().length,
        2,
        reason: 'the preview',
      );
      await _gesture(tester, 'commitBackGesture');
      await tester.pumpAndSettle();
    },
  ),
  (
    "iOS' swipe from the edge",
    _phone,
    TargetPlatform.iOS,
    (tester) async {
      await tester.dragFrom(const Offset(4, 300), const Offset(300, 0));
      await tester.pumpAndSettle();
    },
  ),
  (
    'Esc',
    _desktop,
    TargetPlatform.linux,
    (tester) async {
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    },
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
      await tester.pumpAndSettle();
    },
  ),
  (
    "the page's own",
    _phone,
    TargetPlatform.android,
    (tester) async {
      await tester.tap(
        find.descendant(
          of: find.byType(NfPageHeader),
          matching: find.bySemanticsLabel('Back'),
        ),
      );
      await tester.pumpAndSettle();
    },
  ),
];

typedef _Way = Future<void> Function(WidgetTester tester);

void main() {
  for (final preset in [_phone, _desktop, _tv]) {
    testWidgets('each page opens over the title, and Back gives the same title '
        'back: ${preset.name}', (tester) async {
      final titles = FakeTitleService();
      final app = await _pump(
        tester,
        preset: preset,
        overrides: [
          ...pageOverrides(shelf: _shelf()),
          titleServiceProvider.overrideWithValue(titles),
        ],
      );
      final title = tester.state(_titlePage);
      final loads = titles.loads.length;
      for (final page in SettingsPage.values) {
        await _ask(tester, app, page);
        final why = page.name;
        expect(app.location, _over, reason: why);
        // Never the two panes, and never a second list beside a page.
        expect(find.byType(SettingsPanes), findsNothing, reason: why);
        expect(
          find.byType(AppShell, skipOffstage: false),
          findsOneWidget,
          reason: why,
        );
        expect(tester.state(_titlePage), same(title), reason: why);
        if (page == SettingsPage.addRepository) await _back(tester);
        await _back(tester);
        expect(app.location, kTitlePath, reason: why);
        expect(tester.state(find.byType(TitleScreen)), same(title));
        expect(find.byType(SettingsPlacePage), findsNothing, reason: why);
      }
      expect(titles.loads, hasLength(loads), reason: 'loaded once');
      expect(find.byType(PlayerProbe), findsNothing);
      await _back(tester);
      expect(app.location, '/library');
      expect(tester.takeException(), isNull);
    });
  }

  group('back is', () {
    for (final (name, preset, platform, goBack) in _backs) {
      testWidgets('$name, one step at a time to the title', (tester) async {
        final app = await _pump(tester, preset: preset);
        await _ask(tester, app, SettingsPage.skystream);
        // On a computer the repository stands beside the list, which is no step.
        await _ask(tester, app, SettingsPage.network);
        expect(_placeOf(app), 'network');
        await goBack(tester);
        expect(_placeOf(app), 'skystream');
        await goBack(tester);
        expect(app.location, kTitlePath);
        expect(find.byType(TitleScreen), findsOneWidget);
      }, variant: TargetPlatformVariant.only(platform));
    }
  });

  testWidgets(
    'from the list a system, its repository and Network open over each '
    'other, and Back takes one at a time',
    (tester) async {
      final app = await _pump(tester);
      await _ask(tester, app, SettingsPage.extensions);
      expect(_placeOf(app), 'list');
      // The list shows the first of the four, as in the tab.
      expect(findStop('settings-list.skystream').hitTestable(), findsOneWidget);
      await tester.tap(findStop('settings-list.skystream'));
      await tester.pumpAndSettle();
      expect(_placeOf(app), 'skystream');
      await tester.tap(hubStop(rowStop(_token(1))));
      await tester.pumpAndSettle();
      expect(_placeOf(app), 'skystream/${_token(1)}');
      expect(find.byType(RepositoryPage), findsOneWidget);
      await _ask(tester, app, SettingsPage.network);
      expect(_placeOf(app), 'network');

      for (final place in ['skystream/${_token(1)}', 'skystream', 'list']) {
        await _back(tester);
        expect(_placeOf(app), place);
      }
      await _back(tester);
      expect(app.location, kTitlePath);
    },
  );

  testWidgets('what the search finds opens over the list, at its row', (
    tester,
  ) async {
    final app = await _pump(tester);
    await _ask(tester, app, SettingsPage.extensions);
    // The list starts at its Extensions, and the search is at its head.
    await tester.fling(
      find.byType(SettingsScreen),
      const Offset(0, 2000),
      4000,
    );
    await tester.pumpAndSettle();
    await tester.tap(findStop(settingsSearchStop));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), _l10n.githubProxy);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NfMenuRow, _l10n.githubProxy));
    await tester.pumpAndSettle();
    expect(app.location, _over);
    expect(_placeOf(app), 'network');
    expect(
      findStop('settings-network.github-proxy').hitTestable(),
      findsOneWidget,
    );
    await _back(tester);
    expect(_placeOf(app), 'list');
    await _back(tester);
    expect(app.location, kTitlePath);
  });

  testWidgets('asked for again where it is, a page is not laid over itself', (
    tester,
  ) async {
    final app = await _pump(tester);
    await _ask(tester, app, SettingsPage.stremio);
    await _ask(tester, app, SettingsPage.stremio);
    // Another row of the same page: the page stands on it.
    await _ask(tester, app, SettingsPage.stremioDiscover);
    expect(find.byType(StremioPage, skipOffstage: false), findsOneWidget);
    await _back(tester);
    expect(app.location, kTitlePath);
  });

  // Android's gesture shows the page below while the one on top is still there.
  testWidgets(
    'an address that needed Network first is in its form again on the '
    'way back, and under no gesture that is let go',
    (tester) async {
      const address = 'https://r.test/repo.json';
      final stage = HubStage(shelf: _shelf());
      stage.catalog.onAdd = (_, _) async => throw const CatalogUnreachable(
        system: ExtensionSystem.skystream,
        subject: 'skystream:$githubFileServer',
        code: CatalogFaultCode.noHost,
        host: githubFileServer,
      );
      final app = await _pump(
        tester,
        overrides: stage.overrides(await testPreferences(), facts: _facts()),
      );
      final form = find.byType(NfForm, skipOffstage: false);
      await _ask(tester, app, SettingsPage.skystream);
      await tester.tap(findStop('settings-skystream.add-new'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(EditableText).last, address);
      await tester.pumpAndSettle();
      await tester.tap(findStop('form.add'));
      await tester.pumpAndSettle();
      await tester.tap(findStop('form.way'));
      await tester.pumpAndSettle();
      expect(_placeOf(app), 'network');
      expect(form, findsNothing);

      await _gesture(tester, 'startBackGesture');
      await tester.pump();
      await _gesture(tester, 'updateBackGestureProgress', .5);
      await tester.pump();
      await tester.pump();
      expect(
        find.byType(ExtensionHubPage),
        findsOneWidget,
        reason: 'the preview',
      );
      expect(form, findsNothing);
      await _gesture(tester, 'cancelBackGesture');
      await tester.pumpAndSettle();
      expect(_placeOf(app), 'network');
      expect(form, findsNothing);

      await _back(tester);
      expect(_placeOf(app), 'skystream');
      expect(form, findsOneWidget);
      expect(
        tester
            .widget<EditableText>(find.byType(EditableText).last)
            .controller
            .text,
        address,
      );
      await tester.tap(findStop('form.cancel'));
      await tester.pumpAndSettle();
      expect(form, findsNothing);
      await _back(tester);
      expect(app.location, kTitlePath);
    },
  );

  for (final preset in [_phone, _tv]) {
    testWidgets("the title's sources wait below Extensions as they were: "
        '${preset.name}', (tester) async {
      final calls = FakeSourcesCalls();
      final (app, titles) = await _pumpLoaded(
        tester,
        stremioLoaded(),
        calls,
        preset: preset,
      );
      titles.loads.single.answer(stremioLoaded());
      await tester.pumpAndSettle();
      // Nobody is on by the time it is asked.
      calls.nuvioActive = false;
      if (preset.isTv) {
        expectFocus('title-find-streams');
        await press(tester, 'O');
      } else {
        await tester.tap(findStop('title-find-streams'));
      }
      await tester.pumpAndSettle();
      calls.stremioCalls.single.send(
        const StremioStreamsProgress(gap: StremioStreamsGap.noStreamAddons),
      );
      await tester.pumpAndSettle();
      final sources = find.byType(SourceList);
      final panel = tester.element(sources);
      if (preset.isTv) {
        await press(tester, 'D');
        expectFocus('sources-extensions');
        await press(tester, 'O');
      } else {
        await tester.tap(findStop('sources-extensions'));
      }
      await tester.pumpAndSettle();
      expect(_placeOf(app), 'list');
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(sources, findsNothing);

      await _back(tester);
      expect(app.location, kTitlePath);
      expect(tester.element(sources), same(panel));
      expect(findStop('sources-extensions').hitTestable(), findsOneWidget);
      if (preset.isTv) expectFocus('sources-extensions');
      expect(calls.stremioCalls, hasLength(1));
      expect(calls.nuvioCalls, isEmpty);
      expect(titles.loads, hasLength(1));
      expect(find.byType(PlayerProbe, skipOffstage: false), findsNothing);
      // The next one is the panel's.
      await _back(tester);
      expect(app.location, kTitlePath);
      expect(sources, findsNothing);
    });
  }

  testWidgets('a TMDB key and an extension from a page of Settings are for the '
      'panel below, and an install that ends after the return too', (
    tester,
  ) async {
    final calls = FakeSourcesCalls(nuvioActive: false);
    final (app, titles) = await _pumpLoaded(tester, stremioLoaded(), calls);
    titles.loads.single.answer(stremioLoaded());
    await tester.pumpAndSettle();
    await tester.tap(findStop('title-find-streams'));
    await tester.pumpAndSettle();
    calls.stremioCalls.single.send(
      const StremioStreamsProgress(gap: StremioStreamsGap.noStreamAddons),
    );
    await tester.pumpAndSettle();
    await tester.tap(findStop('sources-extensions'));
    await tester.pumpAndSettle();
    calls
      ..hasTmdbKey = true
      ..switchOn(scrapers: 1, ids: {scraperOne});
    await tester.pumpAndSettle();
    expect(calls.nuvioCalls, isEmpty, reason: 'not under Settings');
    await _back(tester);
    expect(app.location, kTitlePath);
    expect(calls.nuvioCalls.single.request.normalizedId, 'tt0816692');
    expect(calls.stremioCalls, hasLength(1));

    calls.switchOn(scrapers: 1, addons: 1, ids: {scraperOne, addonA.id});
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(calls.stremioCalls, hasLength(2));
    expect(calls.nuvioCalls, hasLength(1));
  });

  testWidgets('a title that waits to play by itself plays, but not once '
      'Settings has come over it', (tester) async {
    final player = find.byType(PlayerProbe, skipOffstage: false);
    for (final isCovered in [false, true]) {
      final (app, titles) = await _pumpLoaded(
        tester,
        skyLoaded(),
        FakeSourcesCalls(),
        autoPlay: true,
      );
      Future<void> draw() async {
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
      }

      expect(find.text('Opening…'), findsOneWidget);
      if (isCovered) {
        app.container
            .read(appNavigatorProvider)
            .openSettings(SettingsPage.network);
        await draw();
        expect(_placeOf(app), 'network');
      }
      titles.loads.single.answer(skyLoaded());
      await draw();
      await tester.pumpAndSettle();
      expect(player, isCovered ? findsNothing : findsOneWidget);
      if (isCovered) {
        expect(_placeOf(app), 'network');
        await _back(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(app.location, kTitlePath);
        expect(find.text('Opening…'), findsNothing);
        expect(player, findsNothing);
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  group('the Settings tab', () {
    testWidgets('keeps its place, its note, its scroll and its focus, with the '
        'same page open in it', (tester) async {
      final app = await _pump(tester, under: '/settings/skystream');
      final container = app.container;
      final note = container.read(settingsNoteProvider)
        ..leave(SettingsPlace.tryParse('general'));
      var told = 0;
      void hear() => told++;
      note.addListener(hear);
      addTearDown(() => note.removeListener(hear));

      await _ask(tester, app, SettingsPage.skystream);
      expect(
        find.byType(ExtensionHubPage, skipOffstage: false),
        findsNWidgets(2),
      );
      // The keys walk the page over the title: the same stops lie below.
      await press(tester, 'DDD');
      final focused = focusedStopId();
      expect(focused, startsWith('settings-skystream'));
      final page = find.byType(SettingsPlacePage);
      expect(page, findsOneWidget);
      expect(
        find.descendant(
          of: page,
          matching: find.byElementPredicate(
            (element) => element == FocusManager.instance.primaryFocus?.context,
          ),
        ),
        findsOneWidget,
        reason: 'the focus is on the page over the title',
      );
      final memory = FocusMemory.of(tester.element(page));
      const tab = ValueKey<String>('/settings/skystream');
      expect(memory.lastFocused(tab), isNull, reason: "the tab's own memory");

      await _back(tester);
      expect(told, 0, reason: 'nothing is left for the tab');
      expect(note.isFor(SettingsPlace.tryParse('general')), isTrue);
      expect(_under(app), '/settings/skystream');
      await _back(tester);
      expect(app.location, '/settings/skystream');
      expect(find.byType(ExtensionHubPage), findsOneWidget);
    });

    testWidgets('is where it was when it is not the one below', (tester) async {
      final app = await pumpRouterApp(
        tester,
        location: '/settings/app/developer',
        overrides: pageOverrides(shelf: _shelf()),
      );
      final navigator = app.container.read(appNavigatorProvider)
        ..goTab(AppDestination.library);
      await tester.pumpAndSettle();
      unawaited(navigator.openTitle(_title));
      await tester.pumpAndSettle();
      await _ask(tester, app, SettingsPage.network);
      await _back(tester);
      await _back(tester);
      navigator.goTab(AppDestination.settings);
      await tester.pumpAndSettle();
      expect(settingsPlaceIn(app.router.state.uri).toString(), 'app/developer');
    });
  });

  testWidgets(
    'another tab that a page there leads to is gone to, and the title '
    'goes',
    (tester) async {
      final app = await _pump(tester);
      await _ask(tester, app, SettingsPage.skystream);
      app.container.read(appNavigatorProvider).openTab(AppDestination.home);
      await tester.pumpAndSettle();
      expect(app.location, '/home');
      expect(_titlePage, findsNothing);
    },
  );

  testWidgets('from the player Settings is the tab, as ever', (tester) async {
    final app = await _pump(tester);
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
    expect(app.location, kPlayerPath);
    await _ask(tester, app, SettingsPage.network);
    expect(app.location, '/settings/network');
    expect(_titlePage, findsNothing);
  });

  group('the page stays', () {
    testWidgets('in a phone that is turned', (tester) async {
      final app = await _pump(tester);
      await _ask(tester, app, SettingsPage.extensions);
      await tester.tap(findStop('settings-list.skystream'));
      await tester.pumpAndSettle();
      for (final size in const [Size(844, 390), Size(390, 844)]) {
        await _resize(tester, size);
        expect(_placeOf(app), 'skystream', reason: '$size');
        expect(find.byType(ExtensionHubPage), findsOneWidget);
        expect(tester.takeException(), isNull, reason: '$size');
      }
      await _back(tester);
      expect(_placeOf(app), 'list');
      await _back(tester);
      expect(app.location, kTitlePath);
    });

    testWidgets(
      'in a window dragged through every width, with the tab below in '
      'the other spelling',
      (tester) async {
        final app = await _pump(
          tester,
          preset: _desktop,
          under: '/settings?at=skystream',
        );
        final title = tester.state(_titlePage);
        await _ask(tester, app, SettingsPage.skystream);
        for (final width in [1280.0, 960.0, 820.0, 500.0, 900.0, 1440.0]) {
          await _resize(tester, Size(width, 800));
          expect(_placeOf(app), 'skystream', reason: '$width');
          expect(tester.state(_titlePage), same(title), reason: '$width');
          expect(tester.takeException(), isNull, reason: '$width');
        }
        await _back(tester);
        expect(app.location, kTitlePath);
      },
    );

    testWidgets('when the system has stopped the app: it comes back over its '
        'title', (tester) async {
      final app = await _pump(tester);
      await _ask(tester, app, SettingsPage.extensions);
      await tester.tap(findStop('settings-list.skystream'));
      await tester.pumpAndSettle();
      await tester.restartAndRestore();
      await tester.pumpAndSettle();
      expect(_placeOf(app), 'skystream');
      expect(find.byType(ExtensionHubPage), findsOneWidget);
      await _back(tester);
      expect(_placeOf(app), 'list');
      await _back(tester);
      expect(app.location, kTitlePath);
      expect(
        tester.widget<TitleScreen>(find.byType(TitleScreen)).target,
        _title,
      );
      await _back(tester);
      expect(app.location, '/library');
    });
  });

  group('on a computer', () {
    testWidgets('a page of rows stands alone in the middle, no wider than in '
        'Settings, under its own Back', (tester) async {
      final app = await _pump(tester, preset: _desktop);
      await _ask(tester, app, SettingsPage.network);
      final row = tester.getRect(find.byType(NfRow).first);
      expect(row.width, lessThanOrEqualTo(1024));
      expect(row.center.dx, moreOrLessEquals(720, epsilon: 1));
      final back = tester.getRect(findStop('settings-network.back'));
      // Where every page has it: its disc 32 from the window's side.
      expect(back.center.dx, 32 + 20);
      expect(find.byType(SettingsScreen), findsNothing);
      // Settings' own page there has no list to go to.
      expect(findStop('settings-list.network'), findsNothing);
    });

    testWidgets('Extensions is the list, alone, with all four systems: no page '
        'leads from one to the others', (tester) async {
      final app = await _pump(tester, preset: _desktop);
      await _ask(tester, app, SettingsPage.extensions);
      expect(_placeOf(app), 'list');
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byType(SettingsPanes), findsNothing);
      expect(find.byType(SettingsPageView), findsNothing);
      final row = tester.getRect(find.byType(NfRow).first);
      expect(row.width, lessThanOrEqualTo(1024));
      expect(row.center.dx, moreOrLessEquals(720, epsilon: 1));
      for (final system in ExtensionSystem.values) {
        expect(
          findStop('settings-list.${system.name}').hitTestable(),
          findsOneWidget,
          reason: system.name,
        );
      }
      await tester.tap(findStop('settings-list.stremio'));
      await tester.pumpAndSettle();
      expect(_placeOf(app), 'stremio');
      await _back(tester);
      expect(_placeOf(app), 'list');
      await tester.tap(findStop('settings-list.back'));
      await tester.pumpAndSettle();
      expect(app.location, kTitlePath);
    });

    testWidgets(
      'an extension page shows its two halves, and a repository opens '
      'beside the list, which is no step for Back',
      (tester) async {
        final app = await _pump(tester, preset: _desktop);
        await _ask(tester, app, SettingsPage.skystream);
        final list = find.byType(ExtensionHubPage);
        final open = find.byType(RepositoryPage);
        expect(
          tester.getRect(open).left,
          greaterThan(tester.getRect(list).right),
        );
        final hub = tester.state(list);
        await tester.tap(hubStop(rowStop(_token(1))));
        await tester.pumpAndSettle();
        expect(tester.widget<RepositoryPage>(open).token, _token(1));
        expect(
          tester.state(list),
          same(hub),
          reason: 'the list keeps its place',
        );
        await _back(tester);
        expect(app.location, kTitlePath);
      },
    );

    testWidgets('what is open beside the list stays in a window that has room '
        'for one half, and Back closes it there', (tester) async {
      final app = await _pump(tester, preset: _desktop);
      await _ask(tester, app, SettingsPage.skystream);
      final open = find.byType(RepositoryPage);
      await tester.tap(hubStop(rowStop(_token(1))));
      await tester.pumpAndSettle();
      await _resize(tester, const Size(600, 800));
      expect(tester.widget<RepositoryPage>(open).token, _token(1));
      expect(find.byType(ExtensionHubPage), findsNothing);
      await _back(tester);
      expect(app.location, _over);
      expect(open, findsNothing);
      expect(find.byType(ExtensionHubPage), findsOneWidget);
      await _back(tester);
      expect(app.location, kTitlePath);
    });

    // The router's pages are those of the window there is: what was opened in
    // two halves is a page over the list where there is room for one.
    testWidgets('made narrow, the window leads back from what was open beside '
        'the list by a swipe too', (tester) async {
      final app = await _pump(tester, preset: _tablet);
      await _ask(tester, app, SettingsPage.skystream);
      await tester.tap(hubStop(rowStop(_token(1))));
      await tester.pumpAndSettle();
      await _resize(tester, const Size(600, 834));
      expect(_placeOf(app), 'skystream/${_token(1)}');
      for (final place in ['skystream', kTitlePath]) {
        await tester.dragFrom(const Offset(4, 300), const Offset(500, 0));
        await tester.pumpAndSettle();
        expect(_placeOf(app), place);
      }
    }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

    testWidgets('made wide, the window has no step more for Back, and nothing '
        'is lost on the way there and back', (tester) async {
      final app = await _pump(tester, preset: _desktop);
      await _ask(tester, app, SettingsPage.extensions);
      await tester.tap(findStop('settings-list.skystream'));
      await tester.pumpAndSettle();
      await _resize(tester, _narrow);
      await tester.tap(hubStop(rowStop(_token(1))));
      await tester.pumpAndSettle();
      final open = find.byType(RepositoryPage);
      final list = find.byType(ExtensionHubPage);
      double offsetOf(Finder page) => tester
          .stateList<ScrollableState>(
            find.descendant(of: page, matching: find.byType(Scrollable)),
          )
          .map((at) => at.position.pixels)
          .fold(0, math.max);
      await tester.drag(open, const Offset(0, -700));
      await tester.pumpAndSettle();
      final offset = offsetOf(open);
      expect(offset, greaterThan(400));
      // The names wrap less in a wide window, so the same row lies less far down.
      final row = _firstStopIn(open);
      for (var i = 0; i < 2; i++) {
        await _resize(tester, _wide);
        expect(tester.widget<RepositoryPage>(open).token, _token(1));
        expect(list, findsOneWidget);
        expect(_firstStopIn(open), row);
        expect(find.byType(ExtensionHubPage, skipOffstage: false), findsOne);
        await _resize(tester, _narrow);
        expect(tester.widget<RepositoryPage>(open).token, _token(1));
        expect(list, findsNothing);
        expect(offsetOf(open), moreOrLessEquals(offset, epsilon: 1));
      }
      await _resize(tester, _wide);
      await _back(tester);
      expect(_placeOf(app), 'list');
      await _back(tester);
      expect(app.location, kTitlePath);
    });

    testWidgets('the list keeps its place under what was opened beside it, and '
        'beside it again', (tester) async {
      final app = await _pump(
        tester,
        preset: _desktop,
        overrides: pageOverrides(shelf: _shelf(count: 40)),
      );
      await _ask(tester, app, SettingsPage.skystream);
      Finder rowOf(int at) => hubStop(rowStop(_token(at)));
      // The repositories that can be pressed, from the top.
      List<int> shown() =>
          [
            for (var i = 0; i < 40; i++)
              if (rowOf(i).hitTestable().evaluate().isNotEmpty) i,
          ]..sort(
            (a, b) => tester
                .getTopLeft(rowOf(a))
                .dy
                .compareTo(tester.getTopLeft(rowOf(b)).dy),
          );
      final first = shown();
      await tester.drag(rowOf(first[3]), const Offset(0, -700));
      await tester.pumpAndSettle();
      final now = shown();
      expect(now, isNot(contains(first.first)));
      final opened = now[2];
      await tester.tap(rowOf(opened));
      await tester.pumpAndSettle();
      expect(shown().first, now.first);
      await _resize(tester, _narrow);
      expect(find.byType(ExtensionHubPage), findsNothing);
      await _back(tester);
      expect(_placeOf(app), 'skystream');
      expect(shown().take(3), contains(now[1]));
      await tester.tap(rowOf(opened));
      await tester.pumpAndSettle();
      await _resize(tester, _wide);
      expect(_placeOf(app), 'skystream/${_token(opened)}');
      expect(shown().take(3), contains(now[1]));
    });

    testWidgets('a window that crosses the border moves nothing but its own '
        'halves', (tester) async {
      final app = await _pump(tester, preset: _desktop);
      await _ask(tester, app, SettingsPage.skystream);
      await tester.tap(hubStop(rowStop(_token(1))));
      await tester.pumpAndSettle();
      for (final size in [_narrow, _wide, _narrow]) {
        tester.view.physicalSize = size * tester.view.devicePixelRatio;
        await tester.pump();
        final before = tester.getRect(find.byType(RepositoryPage));
        // The router's pages change now, and no transition runs.
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));
        expect(find.byType(RepositoryPage), findsOneWidget, reason: '$size');
        expect(tester.getRect(find.byType(RepositoryPage)), before);
        final route = ModalRoute.of(
          tester.element(find.byType(RepositoryPage)),
        )!;
        expect(route.isCurrent, isTrue);
        expect(route.animation!.isCompleted, isTrue);
      }
    });

    group('with a repository open beside the list,', () {
      final third = 'skystream/${_token(2)}';

      Future<(RouterHarness, HubStage)> opened(WidgetTester tester) async {
        final stage = HubStage(shelf: _shelf());
        final app = await _pump(
          tester,
          preset: _desktop,
          overrides: stage.overrides(await testPreferences(), facts: _facts()),
        );
        await _ask(tester, app, SettingsPage.skystream);
        await tester.tap(hubStop(rowStop(_token(2))));
        await tester.pumpAndSettle();
        expect(find.byType(ExtensionHubPage), findsOneWidget);
        expect(_placeOf(app), third);
        return (app, stage);
      }

      testWidgets('the pages wait while another lies over them', (
        tester,
      ) async {
        final (app, _) = await opened(tester);
        await _ask(tester, app, SettingsPage.network);
        await _resize(tester, _narrow);
        expect(
          await _wayBack(tester, app),
          'network > $third > skystream > $kTitlePath',
        );
      });

      testWidgets('they wait while a question lies over them', (tester) async {
        final (app, _) = await opened(tester);
        _askSomething(tester);
        await tester.pumpAndSettle();
        await _resize(tester, _narrow);
        expect(find.text('Sure?'), findsOneWidget);
        await _back(tester);
        expect(find.text('Sure?'), findsNothing);
        expect(await _wayBack(tester, app), '$third > skystream > $kTitlePath');
      });

      testWidgets('a window that crosses the border in every frame ends with '
          'the pages it has room for', (tester) async {
        final (app, _) = await opened(tester);
        for (final size in [_narrow, _wide, _narrow, _wide, _wide, _narrow]) {
          tester.view.physicalSize = size * tester.view.devicePixelRatio;
          await tester.pump();
        }
        await tester.pumpAndSettle();
        expect(await _wayBack(tester, app), '$third > skystream > $kTitlePath');
      });

      testWidgets('Back in the moment in which the window grows closes one '
          'page', (tester) async {
        final (app, _) = await opened(tester);
        await _resize(tester, _narrow);
        await tester.binding.handlePopRoute();
        tester.view.physicalSize = _wide * tester.view.devicePixelRatio;
        await tester.pumpAndSettle();
        expect(await _wayBack(tester, app), 'skystream > $kTitlePath');
      });

      for (final (name, size) in [('', _wide), (' made narrow', _narrow)]) {
        testWidgets('one that goes under another page of a window$name leaves '
            'the list, and that page as it is', (tester) async {
          final (app, stage) = await opened(tester);
          await _ask(tester, app, SettingsPage.network);
          await _resize(tester, size);
          stage.shelve(_shelf(count: 2));
          await tester.pumpAndSettle();
          expect(
            await _wayBack(tester, app),
            'network > skystream > $kTitlePath',
          );
        });

        // The router's pages follow the window once the question is gone.
        testWidgets('one that goes with the answer to a question over a '
            'window$name leaves the list', (tester) async {
          final (app, stage) = await opened(tester);
          _askSomething(tester);
          await tester.pumpAndSettle();
          await _resize(tester, size);
          Navigator.of(tester.element(find.text('Sure?'))).pop();
          stage.shelve(_shelf(count: 2));
          await tester.pumpAndSettle();
          expect(await _wayBack(tester, app), 'skystream > $kTitlePath');
        });
      }

      testWidgets('another that opens by itself under a page waits there', (
        tester,
      ) async {
        final (app, _) = await opened(tester);
        await _ask(tester, app, SettingsPage.network);
        final first = 'skystream/${_token(0)}';
        tester
            .widgetList<SettingsPlacePage>(
              find.byType(SettingsPlacePage, skipOffstage: false),
            )
            .singleWhere((page) => page.beside != null)
            .onGo(SettingsPlace.tryParse(first)!);
        await tester.pumpAndSettle();
        expect(await _wayBack(tester, app), 'network > $first > $kTitlePath');
      });
    });

    testWidgets('asked for again, the list is not laid over what stands beside '
        'it', (tester) async {
      final app = await _pump(tester, preset: _desktop);
      await _ask(tester, app, SettingsPage.skystream);
      await tester.tap(hubStop(rowStop(_token(1))));
      await tester.pumpAndSettle();
      await _ask(tester, app, SettingsPage.skystream);
      expect(_placeOf(app), 'skystream/${_token(1)}');
      await _back(tester);
      expect(app.location, kTitlePath);
    });

    for (final (name, size, steps) in [
      ('beside its list', _wide, [kTitlePath]),
      (
        'over its list in a window that is narrow by then',
        _narrow,
        ['skystream', kTitlePath],
      ),
    ]) {
      testWidgets('when the system has stopped the app, what was open beside '
          'the list comes back $name', (tester) async {
        final app = await _pump(tester, preset: _desktop);
        await _ask(tester, app, SettingsPage.skystream);
        await tester.tap(hubStop(rowStop(_token(1))));
        await tester.pumpAndSettle();
        // The page that goes is never drawn in the new size.
        tester.view.physicalSize = size * tester.view.devicePixelRatio;
        await tester.restartAndRestore();
        await tester.pumpAndSettle();
        final open = find.byType(RepositoryPage);
        expect(tester.widget<RepositoryPage>(open).token, _token(1));
        expect(
          find.byType(ExtensionHubPage),
          size == _wide ? findsOneWidget : findsNothing,
        );
        for (final place in steps) {
          await _back(tester);
          expect(_placeOf(app), place);
        }
      });
    }

    testWidgets('a key goes into what it opened', (tester) async {
      final app = await _pump(tester, preset: _desktop);
      await _ask(tester, app, SettingsPage.skystream);
      await press(tester, 'D');
      for (var i = 0; i < 20; i++) {
        if (focusedStopId() == rowStop(_token(1))) break;
        await press(tester, 'D');
      }
      expect(focusedStopId(), rowStop(_token(1)));
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(focusedStopId(), startsWith('settings-skystream-${_token(1)}'));
      // Made narrow, the page below has the row that it was opened by.
      await _resize(tester, _narrow);
      await _back(tester);
      expect(_placeOf(app), 'skystream');
      expect(focusedStopId(), rowStop(_token(1)));
    });
  });

  testWidgets('a TV starts on the first stop of the page, which says its name '
      'once', (tester) async {
    final app = await _pump(tester, preset: _tv);
    for (final (page, name, first) in [
      (SettingsPage.network, 'Network', 'settings-network.'),
      (SettingsPage.skystream, _l10n.settingsSkystream, 'settings-skystream'),
      (SettingsPage.stremio, _l10n.stremioAddons, 'settings-stremio'),
      // Their first rows have a caption of their own.
      (SettingsPage.accounts, 'Accounts', 'settings-accounts.'),
      (SettingsPage.remote, 'Phone remote', 'settings-remote.'),
      (
        SettingsPage.integrations,
        _l10n.settingsIntegrations,
        'settings-integrations.',
      ),
    ]) {
      // A remote's key: the focus shows.
      await press(tester, 'D');
      await _ask(tester, app, page);
      expect(focusedStopId(), startsWith(first), reason: page.name);
      expect(find.text(name), findsOneWidget, reason: page.name);
      expect(find.bySemanticsLabel('Back'), findsNothing, reason: page.name);
      await _back(tester);
    }
    expect(app.location, kTitlePath);
  });

  testWidgets('a TV goes from the list into a system and back to its row', (
    tester,
  ) async {
    final app = await _pump(tester, preset: _tv);
    await press(tester, 'D');
    await _ask(tester, app, SettingsPage.extensions);
    expect(_placeOf(app), 'list');
    expect(find.bySemanticsLabel('Back'), findsNothing);
    expectFocus('settings-list.skystream');
    while (focusedStopId() != 'settings-list.stremio') {
      final before = focusedStopId();
      await press(tester, 'D');
      expect(focusedStopId(), isNot(before));
    }
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(_placeOf(app), 'stremio');
    expect(focusedStopId(), startsWith('settings-stremio'));
    await _back(tester);
    expectFocus('settings-list.stremio');
    await _back(tester);
    expect(app.location, kTitlePath);
  });

  testWidgets('a TV whose repository goes, and its row with it, starts on the '
      'list anew', (tester) async {
    final stage = HubStage(shelf: _shelf());
    final app = await _pump(
      tester,
      preset: _tv,
      overrides: stage.overrides(
        await testPreferences(),
        facts: _facts(isTv: true),
      ),
    );
    await press(tester, 'D');
    await _ask(tester, app, SettingsPage.skystream);
    for (var i = 0; i < 30 && focusedStopId() != rowStop(_token(2)); i++) {
      await press(tester, 'D');
    }
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(_placeOf(app), 'skystream/${_token(2)}');
    stage.shelve(_shelf(count: 2));
    await tester.pumpAndSettle();
    expect(_placeOf(app), 'skystream');
    expect(focusedStopId(), startsWith('settings-skystream.'));
  });

  testWidgets('a repository that goes while its page lies under a question or '
      'another page closes its page alone', (tester) async {
    final stage = HubStage(shelf: _shelf());
    final app = await _pump(
      tester,
      overrides: stage.overrides(await testPreferences(), facts: _facts()),
    );
    await _ask(tester, app, SettingsPage.skystream);
    await tester.tap(hubStop(rowStop(_token(2))));
    await tester.pumpAndSettle();
    expect(_placeOf(app), 'skystream/${_token(2)}');
    _askSomething(tester);
    await tester.pumpAndSettle();
    stage.shelve(_shelf(count: 2));
    await tester.pumpAndSettle();
    expect(find.text('Sure?'), findsOneWidget, reason: 'it is not the page');
    await _back(tester);
    expect(find.text('Sure?'), findsNothing);
    expect(_placeOf(app), 'skystream');
    await _back(tester);
    expect(app.location, kTitlePath);
  });

  group('without the mark of a push it is the page in the Settings tab:', () {
    for (final (link, lands) in [
      ('$_over?at=skystream', '/settings/skystream'),
      (_over, '/settings'),
      ('$_over?at=app/nothing', '/settings/app'),
      ('$_over?at=%FF', '/settings'),
    ]) {
      testWidgets(link, (tester) async {
        late RouterHarness app;
        Future<void> goes(String from, Future<void> Function() there) async {
          // go_router and the framework say it when they can't read a query.
          final reports = await reportsDuring(there);
          expect(reports.where((report) => !outsideTheApp(report)), isEmpty);
          expect(app.location, lands, reason: from);
          expect(find.byType(AppShell), findsOneWidget, reason: from);
          app.router.go('/library');
          await tester.pumpAndSettle();
        }

        final address = 'skystreamapp://open$link';
        await goes('the link that opened the app', () async {
          app = await pumpRouterApp(
            tester,
            location: address,
            overrides: pageOverrides(),
          );
        });
        await goes('a link to a running app', () async {
          await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
            'flutter/navigation',
            const JSONMethodCodec().encodeMethodCall(
              MethodCall('pushRouteInformation', {
                'location': address,
                'state': null,
              }),
            ),
            (_) {},
          );
          await tester.pumpAndSettle();
        });
        await goes('a stray go', () async {
          app.router.go(link);
          await tester.pumpAndSettle();
        });
      });
    }
  });

  testWidgets('a page that is no longer there is the nearest one that is', (
    tester,
  ) async {
    final app = await _pump(tester);
    for (final (place, shown) in [
      ('app/nothing', find.byType(SettingsPlacePage)),
      ('nothing', find.byType(SettingsScreen)),
      ('%FF', find.byType(SettingsScreen)),
    ]) {
      final reports = await reportsDuring(() async {
        unawaited(
          app.router.push<void>('$_over?at=$place', extra: SettingsPushed()),
        );
        await tester.pumpAndSettle();
      });
      expect(reports.where((report) => !outsideTheApp(report)), isEmpty);
      expect(shown, findsOneWidget, reason: place);
      await _back(tester);
      expect(app.location, kTitlePath, reason: place);
    }
  });
}
