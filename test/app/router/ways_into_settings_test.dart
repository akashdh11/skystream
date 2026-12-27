// The ways from the rest of the app into Settings (plan 6G, 6G-6; contract 3):
// who sends a person there and to which page, that no way is missing here, and
// that each page is where its button's words say, in one pane, in two and on a
// TV, with the tab the person came from as they left it. From a title page they
// are over that (settings_over_title_test.dart).
//
// That a button asks for its page is held beside the screen it stands on; the
// first table names those tests. Those that the app on its real router can show
// without a made-up server are pressed here, all the way.
import 'dart:async' show unawaited;
import 'dart:io' show Directory, File;

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show FocusStop, NfEmptyState, NfForm;
import 'package:sky_core/sky_core.dart'
    show AppDestination, DeviceFacts, SettingsPage, TmdbKind, TmdbTitle;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/app/router/routes.dart' show kTitlePath;
import 'package:skystream/app/router/settings_location.dart'
    show kSettingsOverTitlePath, settingsPlaceIn, settingsPlaceOverTitle;
import 'package:skystream/app/shell/app_shell.dart' show AppShell;
import 'package:skystream/common/extensions/debrid_settings.dart'
    show DebridRefused;
import 'package:skystream/common/extensions/debrid_answer.dart'
    show DebridProvider;
import 'package:skystream/common/metadata/explore_feed.dart'
    show exploreFeedProvider;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/explore/application/explore_catalogs.dart'
    show ExploreCatalogsState, exploreCatalogsProvider;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../features/explore/support/explore_catalogs_fakes.dart';
import '../../features/explore/support/explore_fakes.dart';
import '../../features/extensions/support/stremio_stage.dart';
import '../../support/pump_router_app.dart';
import '../support/test_preferences.dart';

final _l10n = AppLocalizationsEn();

/// Every file of the app that names a page of Settings to go to, with the pages,
/// and the tests that press its button. Who adds a way adds it here, looks at
/// where it lands, and writes that test.
const Map<String, (Set<SettingsPage>, List<String>)> _ways = {
  // A tracker that ended the sign-in.
  'app/bootstrap/app_startup.dart': (
    {SettingsPage.accounts},
    ['test/app/shell/tracker_news_test.dart'],
  ),
  // "Edit profiles", in the menu under the picture on Home.
  'features/profiles/presentation/profile_picture.dart': (
    {SettingsPage.profiles},
    ['test/features/profiles/profile_picture_test.dart'],
  ),
  // "Add Repository" and the picker's "Manage extensions"; "Go to Extensions".
  'features/home/application/home_controller.dart': (
    {
      SettingsPage.addRepository,
      SettingsPage.skystream,
      SettingsPage.extensions,
    },
    [
      'test/features/home/home_controller_test.dart',
      'test/features/home/home_screen_test.dart',
      'test/features/home/provider_picker_test.dart',
    ],
  ),
  // "Go to Extensions".
  'features/search/presentation/search_screen.dart': (
    {SettingsPage.extensions},
    ['test/features/search/search_states_test.dart'],
  ),
  // "Go to Extensions" of both: where what is off is switched on again
  // (`SettingsPage.of` its system, where it is the only one).
  'common/extensions/searchable_providers.dart': (
    {SettingsPage.extensions},
    [
      'test/common/extensions/searchable_providers_test.dart',
      'test/features/home/home_controller_test.dart',
      'test/features/search/search_states_test.dart',
    ],
  ),
  // "Manage add-ons": in the header, and with nothing to show.
  'features/explore/application/explore_controller.dart': (
    {SettingsPage.stremio, SettingsPage.stremioDiscover},
    [
      'test/features/explore/explore_stremio_screen_test.dart',
      'test/features/explore/explore_stremio_tv_test.dart',
    ],
  ),
  // "Manage add-ons" of a grid whose add-on has gone, or that has none.
  'common/browse/grid_page_body.dart': (
    {SettingsPage.stremio, SettingsPage.stremioDiscover},
    [
      'test/common/browse/grid_page_body_test.dart',
      'test/features/browse/grid_page_catalog_test.dart',
    ],
  ),
  // The title's extension is missing or off (`SettingsPage.of` its system), the
  // debrid code that is refused, and "Manage add-ons" of a title that no add-on
  // has sources for.
  'features/title/presentation/title_screen.dart': (
    {
      SettingsPage.extensions,
      SettingsPage.accountsDebrid,
      SettingsPage.stremioDiscover,
    },
    [
      'test/features/title/title_states_test.dart',
      'test/features/title/debrid_news_test.dart',
      'test/features/title/title_own_play_test.dart',
    ],
  ),
  // The same of a title that opens in the player at once, as from Continue
  // Watching.
  'features/player/presentation/screen/player_startup.dart': (
    {SettingsPage.extensions},
    ['test/features/player/presentation/player_startup_test.dart'],
  ),
  // Nothing on that gives links, and scrapers that lost their passwords.
  'features/title/presentation/sources_panel.dart': (
    {SettingsPage.extensions, SettingsPage.nuvio},
    ['test/features/title/sources_panel_press_test.dart'],
  ),
  // A download that needs the debrid code.
  'features/library/presentation/downloads_host.dart': (
    {SettingsPage.accountsDebrid},
    ['test/features/library/downloads_live_test.dart'],
  ),
  // "Allow mobile data", or a proxy that is off.
  'features/title/presentation/download_press.dart': (
    {SettingsPage.network},
    ['test/features/title/download_dialogs_test.dart'],
  ),
  'features/title/presentation/sources_saving.dart': (
    {SettingsPage.network},
    ['test/features/title/download_dialogs_test.dart'],
  ),
  'common/downloads/download_progress_dialog.dart': (
    {SettingsPage.network},
    ['test/common/downloads/download_progress_dialog_test.dart'],
  ),
  'features/extensions/presentation/extension_menu.dart': (
    {SettingsPage.network},
    ['test/features/extensions/presentation/extension_detail_test.dart'],
  ),
  'features/extensions/presentation/hub_opens.dart': (
    {SettingsPage.network},
    ['test/features/extensions/presentation/hub_page_test.dart'],
  ),
  // An address of another system's (`SettingsPage.of`).
  'features/extensions/presentation/add_repository_form.dart': (
    {SettingsPage.network},
    ['test/features/extensions/presentation/add_repository_form_test.dart'],
  ),
};

/// Where [_ways] are looked for: not in the navigator that takes them.
const _taker = 'app/router/go_router_app_navigator.dart';

/// The pages [source] names in its code.
Set<SettingsPage> _named(String source) {
  final code = source.replaceAll(RegExp('//.*'), '');
  return {
    for (final match in RegExp(r'\bSettingsPage\.(\w+)').allMatches(code))
      if (match[1] != 'of' && match[1] != 'values')
        SettingsPage.values.byName(match[1]!),
  };
}

const _title = TmdbTitle(TmdbKind.movie, 1);

/// One pane, two, and a TV's.
const _screens = [
  FormFactorPreset.phonePortrait,
  FormFactorPreset.desktop,
  FormFactorPreset.tv,
];

/// The app on its router, whose person has some add-ons, and Explore's catalogs
/// as [catalogs].
Future<(RouterHarness, StremioStage)> _open(
  WidgetTester tester,
  FormFactorPreset preset, {
  String? location,
  ExploreCatalogsState? catalogs,
  List<Override> more = const [],
}) async {
  final stage = StremioStage(addons: manyAddons(12, prefix: 'Mine'))
    ..lists(manyAddons(30));
  final app = await pumpRouterApp(
    tester,
    preset: preset,
    location: location,
    overrides: [
      ...stage.hub.overrides(
        await testPreferences(),
        facts: DeviceFacts(
          isTv: preset.isTv,
          isDesktopOs: preset.isDesktopOs,
          osLowRamFlag: false,
          is32BitUserland: false,
          totalRamMb: 4000,
        ),
      ),
      ...stage.more,
      if (catalogs != null) ...[
        exploreFeedProvider.overrideWith(
          () => FixedExploreFeed(exploreStremioFeed),
        ),
        exploreCatalogsProvider.overrideWith(
          () => FixedExploreCatalogs(catalogs),
        ),
      ],
      ...more,
    ],
  );
  return (app, stage);
}

/// Lets what a press began come to its end: the day's check runs on, so a page of
/// an extension system never settles.
Future<void> _wait(WidgetTester tester, {int frames = 16}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// Leaves the form that [asked] opens, by its own button.
Future<void> _leaveForm(WidgetTester tester, SettingsPage asked) async {
  if (asked != SettingsPage.addRepository) return;
  await tester.tap(_stop('form.cancel'));
  await _wait(tester);
  expect(find.byType(NfForm), findsNothing);
}

Finder _stop(String id) => find.byWidgetPredicate(
  (widget) => widget is FocusStop && widget.id == id,
  description: 'the stop $id',
);

String _placeOf(RouterHarness app) {
  final uri = app.router.state.uri;
  final place = app.location == kSettingsOverTitlePath
      ? settingsPlaceOverTitle(uri)
      : settingsPlaceIn(uri);
  return '${place ?? ''}';
}

/// Whether the stop [id] is on the screen, all of it, and can be pressed.
void _expectInSight(WidgetTester tester, String id, String why) {
  final stop = _stop(id);
  expect(stop, findsOneWidget, reason: why);
  final box = tester.getRect(stop);
  final view =
      Offset.zero & tester.view.physicalSize / tester.view.devicePixelRatio;
  expect(box.top, greaterThanOrEqualTo(view.top), reason: '$why: $box');
  expect(box.bottom, lessThanOrEqualTo(view.bottom), reason: '$why: $box');
}

/// Whether the app is at the page that [asked] names, and there where its words
/// say; with [isOverTitle] over the title page, where it stands alone.
void _expectAt(
  WidgetTester tester,
  RouterHarness app,
  SettingsPage asked,
  FormFactorPreset preset, {
  bool isOverTitle = false,
}) {
  final why = '${asked.name} on ${preset.name}';
  final twoPanes = !isOverTitle && preset != FormFactorPreset.phonePortrait;
  expect(
    app.location,
    startsWith(isOverTitle ? kSettingsOverTitlePath : '/settings'),
    reason: why,
  );
  final (String place, String? stop) = switch (asked) {
    SettingsPage.root => ('', null),
    // The list with the four systems; beside a page, the first of them.
    SettingsPage.extensions => (
      twoPanes ? 'skystream' : '',
      'settings-list.skystream',
    ),
    SettingsPage.addRepository => ('skystream', 'form.cancel'),
    SettingsPage.accountsDebrid => ('accounts', 'settings-accounts.debrid'),
    SettingsPage.stremioDiscover => (
      'stremio',
      const StagedAddon.cinemeta().entryStop,
    ),
    SettingsPage.stremio => (
      'stremio',
      manyAddons(1, prefix: 'Mine').single.stop,
    ),
    _ => (asked.name, null),
  };
  expect(_placeOf(app), place, reason: why);
  if (stop != null) _expectInSight(tester, stop, why);
}

/// The words on the screen, for a test that doesn't find its own.
String _words() => [
  for (final one in find.byType(Text).evaluate())
    (one.widget as Text).data ?? '',
].join(' | ');

void main() {
  test('every way into Settings stands in the table, with a test of its '
      'button', () {
    final found = <String, Set<SettingsPage>>{};
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      if (file.path.endsWith('.g.dart')) continue;
      final path = file.path.substring('lib/'.length);
      if (path == _taker) continue;
      final pages = _named(file.readAsStringSync());
      if (pages.isNotEmpty) found[path] = pages;
    }
    expect(found, {
      for (final MapEntry(key: path, value: (pages, _)) in _ways.entries)
        path: pages,
    });
    for (final (_, tests) in _ways.values) {
      for (final test in tests) {
        expect(File(test).existsSync(), isTrue, reason: test);
      }
    }
  });

  for (final preset in _screens) {
    testWidgets('each page that a way asks for is where the words say, and the '
        'tab it was asked from stays as it was: ${preset.name}', (
      tester,
    ) async {
      final (app, _) = await _open(tester, preset);
      final navigator = app.container.read(appNavigatorProvider);
      final asked = {
        for (final (pages, _) in _ways.values) ...pages,
        for (final page in SettingsPage.values)
          if (!const {
            SettingsPage.root,
            SettingsPage.backup,
            SettingsPage.integrations,
          }.contains(page))
            page,
      };
      for (final page in asked) {
        navigator.goTab(AppDestination.explore);
        await _wait(tester);
        unawaited(navigator.openExploreSearch());
        await _wait(tester);
        expect(app.location, '/explore/search');
        navigator.openSettings(page);
        await _wait(tester);
        _expectAt(tester, app, page, preset);
        await _leaveForm(tester, page);
        // What the person had open in that tab is there still.
        navigator.goTab(AppDestination.explore);
        await _wait(tester);
        expect(app.location, '/explore/search', reason: page.name);
      }
    });

    for (final (from, button, asked, catalogs)
        in <(String, String, SettingsPage, ExploreCatalogsState?)>[
          ('/home', _l10n.addRepository, SettingsPage.addRepository, null),
          ('/home', 'Go to Extensions', SettingsPage.extensions, null),
          ('/search', 'Go to Extensions', SettingsPage.extensions, null),
          (
            '/explore',
            'Manage add-ons',
            SettingsPage.stremioDiscover,
            catalogsState(addons: const []),
          ),
        ]) {
      testWidgets('"$button" on an empty $from goes there, and the tab says the '
          'same afterwards: ${preset.name}', (tester) async {
        final (app, _) = await _open(
          tester,
          preset,
          location: from,
          catalogs: catalogs,
        );
        // Explore's header has a button of that name too, for the page itself.
        final press = find.descendant(
          of: find.byType(from == '/explore' ? NfEmptyState : AppShell),
          matching: find.text(button),
        );
        expect(press, findsOneWidget, reason: _words());
        await tester.tap(press);
        await _wait(tester);
        _expectAt(tester, app, asked, preset);
        await _leaveForm(tester, asked);
        app.container
            .read(appNavigatorProvider)
            .goTab(AppDestination.fromPath(from));
        await _wait(tester);
        expect(app.location, from);
        expect(press, findsOneWidget);
      });
    }

    testWidgets('what the title page says of a refused debrid code leads to '
        "debrid's row, or names the way there: ${preset.name}", (tester) async {
      final (app, stage) = await _open(tester, preset);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
      );
      unawaited(app.container.read(appNavigatorProvider).openTitle(_title));
      await _wait(tester);
      stage.debridTurns(
        container,
        const DebridRefused(DebridProvider.realDebrid),
      );
      await _wait(tester);
      if (preset.isTv) {
        // A TV's toasts have no buttons: it names the way.
        expect(
          find.text('Enter it again under Settings, Accounts, Debrid.'),
          findsOneWidget,
          reason: _words(),
        );
        return;
      }
      final settings = find.text('Settings');
      expect(settings, findsOneWidget, reason: _words());
      await tester.tap(settings);
      await _wait(tester);
      _expectAt(
        tester,
        app,
        SettingsPage.accountsDebrid,
        preset,
        isOverTitle: true,
      );
      await tester.binding.handlePopRoute();
      await _wait(tester);
      expect(app.location, kTitlePath);
    });

    testWidgets('each page that a way from a title page asks for is where the '
        'words say, over the title: ${preset.name}', (tester) async {
      final (app, _) = await _open(tester, preset);
      final navigator = app.container.read(appNavigatorProvider);
      unawaited(navigator.openTitle(_title));
      await _wait(tester);
      for (final page in SettingsPage.values) {
        // `SettingsPage.of` a title's own system is among them.
        if (const {
          SettingsPage.root,
          SettingsPage.profiles,
          SettingsPage.backup,
          SettingsPage.integrations,
        }.contains(page)) {
          continue;
        }
        navigator.openSettings(page);
        await _wait(tester);
        _expectAt(tester, app, page, preset, isOverTitle: true);
        await _leaveForm(tester, page);
        await tester.binding.handlePopRoute();
        await _wait(tester);
        expect(app.location, kTitlePath, reason: page.name);
      }
    });
  }
}
