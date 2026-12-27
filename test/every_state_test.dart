// Plan 7C, Task 3: the questions of `every_screen_test.dart` (`askScreens`), asked
// of what a screen turns into: the sheet of sources, a page whose episodes are
// being picked, a title that didn't come, Stremio's pages with add-ons, and a
// phone's tab while its TV plays.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show FocusEngine, FocusMemory, NfToolbar;
import 'package:sky_core/sky_core.dart' show MultimediaContentType;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, press;
import 'package:skystream/common/extensions/debrid_answer.dart' show DebridStep;
import 'package:skystream/common/sources/source_card.dart' show SourceCard;
import 'package:skystream/features/extensions/domain/stremio_rows.dart'
    show StremioTab;
import 'package:skystream/features/extensions/presentation/detail_parts.dart'
    show DetailHeader;
import 'package:skystream/features/remote/application/remote_providers.dart'
    show isSteeredProvider;
import 'package:skystream/features/remote/application/remote_session.dart';
import 'package:skystream/features/remote/presentation/remote_bar.dart';
import 'package:skystream/features/title/presentation/episode_tools.dart'
    show titleSelectStop;
import 'package:skystream/features/title/presentation/sources_panel_header.dart'
    show sourcesCancelStop;
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import 'features/extensions/support/hub_pump.dart' show pumpHub;
import 'features/extensions/support/stremio_stage.dart';
import 'features/remote/support/remote_pages.dart'
    show FakeSession, playingRemote;
import 'features/title/support/page_view_support.dart' show openTitle;
import 'features/title/support/sources_panel_support.dart';
import 'features/title/support/title_fakes.dart' show episodesOf;
import 'support/app_golden.dart' show loadAppTestFonts;
import 'support/ask_screens.dart';
import 'support/pump_router_app.dart' show pumpRouterApp;
import 'support/settings_frame.dart' show settingsPageAt;

final _l10n = AppLocalizationsEn();

const String _longTitle = 'The Long Way Round the Lighthouse at Glass Harbor';

/// Presses [stop], with a remote on a TV ([tv]), after which [shows] is true.
Future<void> _press(
  WidgetTester tester,
  String stop, {
  required bool tv,
  required bool Function() shows,
}) async {
  expect(shows(), isFalse, reason: '$stop has not been pressed');
  final target = findStop(stop).last;
  if (findStop(stop).evaluate().isEmpty) {
    // With large text it is further down than the list is built.
    await tester.scrollUntilVisible(
      findStop(stop),
      100,
      scrollable: find.byType(Scrollable).first,
    );
  }
  if (tv) {
    final context = tester.element(target);
    expect(
      FocusEngine.of(context).focusStop(FocusMemory.routeKeyOf(context), stop),
      isTrue,
    );
    await _pass(tester);
    expectFocus(stop);
    await press(tester, 'O');
  } else {
    await tester.ensureVisible(target);
    await tester.pump();
    await tester.tap(target);
  }
  await _pass(tester);
  expect(shows(), isTrue, reason: 'what $stop opens');
}

/// Lets what a press began come to its end. Nothing here waits for stillness: a
/// wheel that turns while a link is tried has none.
Future<void> _pass(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

const _cinemeta = StagedAddon.cinemeta();
const _quill = StagedAddon(
  'Quill',
  description: 'Films and series from many places, newest first.',
  catalogs: ['movie', 'series'],
  isConfigurable: true,
);
const _orbit = StagedAddon('Orbit', on: false);
const _umbra = StagedAddon('Umbra', needsSetup: true);

/// What the app's directory has, and the first of it.
final _directory = manyAddons(12, prefix: 'Listed');
final _listed = _directory.first;

StremioStage _stage() =>
    StremioStage(addons: const [_cinemeta, _quill, _orbit, _umbra])
      ..lists(_directory);

/// Stremio's page called [name], once [press] is pressed on it if there is one,
/// after which [shows] is true of it, and [has] is one of those to add.
Screen _stremio(
  String name, {
  String? press,
  bool Function(WidgetTester tester)? shows,
  StagedAddon? has,
  bool isOver = false,
}) => screen(name, (tester, preset, {arabic = false}) async {
  final stage = _stage();
  await pumpHub(
    tester,
    stage.hub,
    preset: preset,
    locale: arabic ? arabicLocale : null,
    page: settingsPageAt('stremio'),
    more: stage.more,
  );
  await tester.pumpAndSettle();
  expect(findStop(_cinemeta.stop), findsOneWidget);
  if (press != null) {
    await _press(tester, press, tv: preset.isTv, shows: () => shows!(tester));
  }
  if (has != null && entryRow(has).evaluate().isEmpty) {
    // In large text it is further down.
    final list = find.byType(Scrollable).first;
    await tester.scrollUntilVisible(entryRow(has), 100, scrollable: list);
    tester.state<ScrollableState>(list).position.jumpTo(0);
    await tester.pumpAndSettle();
  }
}, isOver: isOver);

/// The sheet of sources with nine of them.
Future<void> _openSources(
  WidgetTester tester,
  FormFactorPreset preset, {
  bool arabic = false,
}) async {
  final page = await openPanel(
    tester,
    preset: preset,
    title: tmdbLoaded(title: _longTitle),
    nuvio: true,
    downloads: FakeTitleDownloads(),
    locale: arabic ? arabicLocale : null,
    settles: false,
  );
  await page.addons(
    {addonA: linked, addonB: linked},
    [
      for (final height in [2160, 1080, 720, 480]) ...[
        at(height),
        at(
          height,
          by: addonB,
          name: '${height}p WEB-DL DV HDR10 x265 $_longTitle',
        ),
      ],
    ],
  );
  await page.scrapers(
    {scraperOne: NuvioRunOutcome.links},
    [nuvioStream(scraperOne, 'https://one.test/a.mp4')],
  );
  await tester.pump(const Duration(milliseconds: 600));
  expect(find.byType(SourceCard), findsWidgets);
}

final _screens = <String, Screen>{
  'The sheet of sources': screen('Sources', _openSources, isOver: true),
  'The sheet of sources with its details': screen('Sources', (
    tester,
    preset, {
    arabic = false,
  }) async {
    await _openSources(tester, preset, arabic: arabic);
    await _press(
      tester,
      'sources-details',
      tv: preset.isTv,
      shows: () => findStop('sources-details-copy').evaluate().isNotEmpty,
    );
  }, isOver: true),
  'The sheet of sources while debrid works': screen('Stremio Sources', (
    tester,
    preset, {
    arabic = false,
  }) async {
    final page = await openPanel(
      tester,
      preset: preset,
      title: tmdbLoaded(title: _longTitle),
      debrid: debridOn,
      locale: arabic ? arabicLocale : null,
    );
    await page.addons({addonA: linked}, [stremioTorrent(addonA)]);
    await page.settle();
    final torrent = tester.widget<SourceCard>(find.byType(SourceCard).first);
    await _press(
      tester,
      'sources.${torrent.row.id}',
      tv: preset.isTv,
      shows: () => findStop(sourcesCancelStop).evaluate().isNotEmpty,
    );
    page.debrid.step(DebridStep.fetching, 42);
    await tester.pump(const Duration(milliseconds: 600));
  }, isOver: true),
  // Named by whom it asks: without Nuvio it is Stremio's alone.
  'The sheet of sources with nothing in it': screen('Stremio Sources', (
    tester,
    preset, {
    arabic = false,
  }) async {
    final page = await openPanel(
      tester,
      preset: preset,
      title: tmdbLoaded(title: _longTitle),
      locale: arabic ? arabicLocale : null,
      settles: false,
    );
    await page.addons({addonA: StremioQueryOutcome.empty});
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(SourceCard), findsNothing);
    expect(findStop('sources-retry'), findsOneWidget);
  }, isOver: true),
  // Its name has been scrolled away: the episodes stand under it.
  'A page whose episodes are being picked': screen(_longTitle, (
    tester,
    preset, {
    arabic = false,
  }) async {
    final page = await openTitle(
      tester,
      skyLoaded(
        title: _longTitle,
        type: MultimediaContentType.series,
        episodes: episodesOf(30),
      ),
      preset: preset,
      locale: arabic ? arabicLocale : null,
      textScale: tester.platformDispatcher.textScaleFactor,
      downloads: FakeTitleDownloads(),
    );
    await page.land();
    await tester.pumpAndSettle();
    await _press(
      tester,
      titleSelectStop,
      tv: preset.isTv,
      shows: () => find.byType(NfToolbar).evaluate().isNotEmpty,
    );
  }, titled: false),
  "A title that didn't come": screen(_longTitle, (
    tester,
    preset, {
    arabic = false,
  }) async {
    final page = await openTitle(
      tester,
      skyLoaded(title: _longTitle),
      preset: preset,
      locale: arabic ? arabicLocale : null,
      textScale: tester.platformDispatcher.textScaleFactor,
    );
    await page.fail(const ExtensionTimedOut(skyPlugin, Duration(seconds: 90)));
    expect(findStop('title-retry'), findsOneWidget);
  }),
  // On an upright phone a bar stands over the navigation then.
  'Home while the TV plays': screen(
    'Home',
    (tester, preset, {arabic = false}) async {
      await pumpRouterApp(
        tester,
        preset: preset,
        textDirection: directionOf(arabic: arabic),
        location: '/home',
        overrides: [
          isSteeredProvider.overrideWithValue(
            preset.isTv || preset.isDesktopOs,
          ),
          remoteSessionProvider.overrideWith(() => FakeSession(playingRemote)),
        ],
      );
      await tester.pump(const Duration(seconds: 3));
      await _pass(tester);
      expect(
        find.byType(RemoteBar),
        preset == FormFactorPreset.phonePortrait
            ? findsOneWidget
            : findsNothing,
      );
    },
    titled: false,
    inMiddle: true,
  ),
  "A person's add-ons": _stremio(_l10n.stremioAddons),
  'Add-ons to add': _stremio(
    _l10n.stremioAddons,
    press: '$stremioTabs.discover',
    shows: (tester) => stremioStateOf(tester).tab == StremioTab.discover,
    has: _listed,
  ),
  "An add-on's page": _stremio(
    'Quill',
    press: _quill.stop,
    shows: (_) => find.byType(DetailHeader).evaluate().isNotEmpty,
    isOver: true,
  ),
};

void main() {
  // The letters of the test font are twice as wide as the app's.
  setUpAll(loadAppTestFonts);

  askScreens(
    _screens,
    noBar: {'A page whose episodes are being picked'},
    opens: {
      'The sheet of sources': ['sources-by-hand'],
      "A person's add-ons": ['settings-stremio.add'],
    },
  );
}
