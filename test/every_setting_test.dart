// Plan 7C, Task 3: the same questions to Settings' list and to every page it has
// (`askScreens`), and no page without them.
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks;
import 'package:flutter/widgets.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart'
    show MemoryCacheSystem, NonStoringObjectProvider;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfPageHeader;
import 'package:sky_core/sky_core.dart' show LogLevel;
import 'package:sky_data/sync.dart' show SyncDeviceKind;
import 'package:sky_extensions/sky_extensions.dart'
    show CatalogFaultCode, ShelfMark;
import 'package:sky_test/sky_test.dart' show FormFactorPreset;
import 'package:skystream/app/settings/app_settings.dart' show appSettings;
import 'package:skystream/app/settings/subtitle_preview.dart'
    show SubtitlePreview;
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/artwork/artwork_providers.dart'
    show buildSkyImageCacheManager, skyImageCacheManagerProvider;
import 'package:skystream/common/diagnostics/log_tail.dart'
    show LoggedEntry, logTailProvider;
import 'package:skystream/common/settings/settings.dart'
    show PageRow, SettingsPageSpec, SettingsPlace;
import 'package:skystream/common/sync/server_in_use.dart'
    show skyStreamServerProvider;
import 'package:skystream/common/sync/sync.dart' show SyncState, syncProvider;
import 'package:skystream/common/sync/this_device.dart' show thisDeviceProvider;
import 'package:skystream/features/settings/application/licences.dart'
    show LicencedPackage, kOwnPackage, licencedPackagesProvider;
import 'package:skystream/features/settings/presentation/settings_page_view.dart';
import 'package:skystream/features/settings/presentation/settings_search_field.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import 'features/extensions/domain/support/hub_shelf.dart'
    show failureOf, tokenOf;
import 'features/extensions/support/hub_fakes.dart';
import 'features/extensions/support/hub_pump.dart';
import 'features/extensions/support/hub_showcase.dart' show showcase;
import 'features/extensions/support/nuvio_form_stage.dart'
    show NuvioFormStage, openNuvioForm;
import 'features/extensions/support/scraper_page.dart' show ScraperPage;
import 'features/extensions/support/scraper_stage.dart';
import 'features/sync/support/stand_in_sync.dart';
import 'support/app_golden.dart' show loadAppTestFonts;
import 'support/ask_screens.dart';
import 'support/pump_router_app.dart';
import 'support/readable.dart' show cutTexts, outOfReach;
import 'support/settings_frame.dart' show settingsPageAt;

final _l10n = AppLocalizationsEn();

/// Each page of Settings by its place, with its name. The extension systems have
/// nothing installed here.
const _pages = {
  'general': 'General',
  'player': 'Player',
  'player/controls': 'Player controls',
  'subtitles': 'Subtitles',
  'profiles': 'Profiles',
  'accounts': 'Accounts',
  'backup': 'Backup & sync',
  'remote': 'Phone remote',
  'integrations': 'Integrations & metadata',
  'network': 'Network',
  'skystream': 'SkyStream providers',
  'cloudstream': 'CloudStream extensions',
  'nuvio': 'Nuvio plugins',
  'stremio': 'Stremio add-ons',
  'app': 'App data & developer',
  'app/developer': 'Developer options',
  'app/developer/logs': 'Logs',
  'about': 'About',
  'about/licences': 'Open-source licences',
};

/// Windows of every shape: 16:9, wider, twice as wide as that, a monitor on its
/// side, and the least that the app allows.
const _windows = [
  Size(1280, 720),
  Size(1920, 1080),
  Size(2560, 1440),
  Size(3008, 1692),
  Size(3840, 2160),
  Size(2560, 1080),
  Size(3440, 1440),
  Size(3840, 1080),
  Size(5120, 1440),
  Size(1080, 1920),
  Size(800, 600),
];

/// What the pages read from the disk of a device, which syncs with two others.
final _onDisk = [
  skyStreamServerProvider.overrideWithValue(madeUpServer),
  syncProvider.overrideWith(
    () => StandInSync(
      SyncState(
        isOn: true,
        others: [
          madeUpDevice('The television in the living room upstairs'),
          madeUpDevice('', id: 'b2', kind: SyncDeviceKind.phone),
        ],
        syncedAt: DateTime(2026, 12, 25, 9),
        addonsWithoutAddress: const {'Harbour Lights', 'Nimbus'},
      ),
    ),
  ),
  thisDeviceProvider.overrideWith(
    (_) async => (name: 'Made-up computer', kind: SyncDeviceKind.computer),
  ),
  keptAppVersionProvider.overrideWith((_) async => '3.0.0 +300'),
  logTailProvider.overrideWith(
    (_) async => [
      for (final (i, level) in LogLevel.values.indexed)
        LoggedEntry(
          time: DateTime(2026, 12, 25, 9, i),
          level: level,
          text: 'Looked for updates of $i repositories, and found none',
        ),
    ],
  ),
  licencedPackagesProvider.overrideWith(
    (_) async => [
      for (final name in [kOwnPackage, 'dart.dev', 'zlib'])
        LicencedPackage(name, [
          LicenseEntryWithLineBreaks([name], 'The text of a licence.'),
        ]),
    ],
  ),
  skyImageCacheManagerProvider.overrideWith(
    (ref) => buildSkyImageCacheManager(
      ref,
      repo: NonStoringObjectProvider(),
      fileSystem: MemoryCacheSystem(),
    ),
  ),
];

/// Scrapers of each kind: on, off, one that failed, and one for other devices.
ScraperStage _scrapers() => ScraperStage(
  {
    'orbit': [
      scraperOf(
        'Nimbus',
        languages: const ['en', 'hi'],
        types: const ['movie', 'tv'],
        formats: const ['mp4', 'm3u8'],
        description: 'Films and series from many places, newest first.',
      ),
      scraperOf('Harbour Lights', types: const ['tv'], isNew: true),
      scraperOf('Lumen', marks: const {ShelfMark.limited}),
      scraperOf('Tide', marks: const {ShelfMark.notHere}),
    ],
  },
  on: {scraperId('Nimbus'), scraperId('Lumen')},
  failures: {
    scraperId('Lumen'): failureOf('plugin', CatalogFaultCode.badDownload),
  },
);

final _screens = <String, Screen>{
  for (final MapEntry(key: place, value: name) in {
    '': 'Settings',
    ..._pages,
  }.entries)
    place.isEmpty ? 'Settings' : 'Settings, $place': screen(
      name,
      (tester, preset, {arabic = false}) => pumpRouterApp(
        tester,
        preset: preset,
        textDirection: directionOf(arabic: arabic),
        location: place.isEmpty ? '/settings' : '/settings/$place',
        overrides: _onDisk,
      ),
      // A page says its name there once somebody picks it.
      inPanes: 'Settings',
    ),
  'A hub with extensions': screen(
    _l10n.settingsSkystream,
    (tester, preset, {arabic = false}) => pumpHub(
      tester,
      HubStage(shelf: showcase()),
      preset: preset,
      locale: arabic ? arabicLocale : null,
    ),
  ),
  "A repository's page": screen(
    'Nimbus Official',
    (tester, preset, {arabic = false}) => pumpHub(
      tester,
      HubStage(shelf: showcase()),
      preset: preset,
      locale: arabic ? arabicLocale : null,
      page: settingsPageAt('skystream/${tokenOf('nimbus')}'),
    ),
  ),
  'A hub with scrapers': screen(
    _l10n.nuvioPlugins,
    (tester, preset, {arabic = false}) => ScraperPage(tester, _scrapers()).open(
      preset: preset,
      locale: arabic ? arabicLocale : null,
      body: settingsPageAt('nuvio'),
    ),
  ),
  "A scrapers' repository": screen(
    'orbit',
    (tester, preset, {arabic = false}) => ScraperPage(tester, _scrapers()).open(
      preset: preset,
      locale: arabic ? arabicLocale : null,
      body: settingsPageAt('nuvio/${tokenOf('orbit')}'),
    ),
  ),
  "A scraper's settings": screen(
    'Made up site',
    (tester, preset, {arabic = false}) => openNuvioForm(
      tester,
      NuvioFormStage(),
      preset: preset,
      locale: arabic ? arabicLocale : null,
    ),
    inMiddle: true,
  ),
};

void main() {
  // The letters of the test font are twice as wide as the app's.
  setUpAll(loadAppTestFonts);

  // Who adds a page to Settings adds it above.
  test('no page is missing', () {
    final places = <String>[];
    void walk(SettingsPageSpec page, String place) {
      places.add(place);
      for (final group in page.groups) {
        for (final row in group.rows.whereType<PageRow>()) {
          walk(row.page, '$place/${row.page.id}');
        }
      }
    }

    for (final section in appSettings.groups.expand((group) => group)) {
      walk(section.page, section.id);
    }
    expect(places, unorderedEquals(_pages.keys));
  });

  askScreens(
    _screens,
    noBar: {"A scraper's settings"},
    bare: {'A hub with extensions', 'A hub with scrapers'},
    opens: {
      'Settings, general': ['settings-general.language'],
      'Settings, player': [
        'settings-player.default-player',
        'settings-player.maximum-volume',
      ],
      'Settings, profiles': ['settings-profiles.faces.add'],
      'Settings, accounts': ['settings-accounts.subdl'],
      'Settings, backup': [
        'settings-backup.save',
        'settings-backup.sync-server',
      ],
      'Settings, integrations': ['settings-integrations.tmdb'],
      'Settings, skystream': ['settings-skystream.add'],
      'Settings, app': ['settings-app.reset-data'],
    },
  );

  // The owner's word of 26 December 2026: no page goes by a certain monitor, and
  // what is on a page of Settings stands in the middle of the room beside the
  // list, which stays at the window's start.
  for (final place in _pages.keys) {
    testWidgets('$place stands right in a window of any shape', (tester) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final wide = appSettings.find(SettingsPlace.tryParse(place)!)!.wide;
      for (final direction in TextDirection.values) {
        await pumpRouterApp(
          tester,
          preset: FormFactorPreset.desktop,
          textDirection: direction,
          location: '/settings?at=$place',
          overrides: _onDisk,
        );
        for (final window in _windows) {
          for (final scale in [1.0, if (direction == TextDirection.ltr) 2.0]) {
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            tester.view.physicalSize = window * tester.view.devicePixelRatio;
            await tester.pump(const Duration(milliseconds: 300));
            await tester.pump(const Duration(milliseconds: 300));
            final why = '$window, text x $scale, ${direction.name}';
            expect(tester.takeException(), isNull, reason: why);
            expect(
              cutTexts(tester, mayCut: (above, _) => above is SubtitlePreview),
              isEmpty,
              reason: why,
            );
            expect(outOfReach(tester), isEmpty, reason: why);
            // With one pane it is a page over the list.
            if (window.width < 840) continue;
            (double, double) across(Rect box) => direction == TextDirection.ltr
                ? (box.left, box.right)
                : (window.width - box.right, window.width - box.left);
            final room = window.width - 368 - 48;
            final width = math.min(room, wide ? 1900.0 : 1024.0);
            final start = 368 + ((room - width) / 2).floorToDouble();
            final texts = [
              for (final element
                  in find
                      .descendant(
                        of: find.byType(SettingsPageView),
                        matching: find.byType(RichText),
                      )
                      .hitTestable()
                      .evaluate())
                across(tester.getRect(find.byWidget(element.widget))),
            ];
            for (final (from, to) in texts) {
              expect(from, greaterThanOrEqualTo(start), reason: why);
              expect(to, lessThanOrEqualTo(start + width), reason: why);
            }
            // The page's name, or the arrow back before it, and at the other end
            // the header's buttons.
            final header = [
              for (final element
                  in find
                      .descendant(
                        of: find.byType(NfPageHeader),
                        matching: find.byType(RichText),
                      )
                      .evaluate())
                across(tester.getRect(find.byWidget(element.widget))),
            ];
            expect(
              header.map((one) => one.$1).reduce(math.min),
              inInclusiveRange(start, start + 24),
              reason: why,
            );
            expect(
              header.map((one) => one.$2).reduce(math.max),
              lessThanOrEqualTo(start + width),
              reason: why,
            );
            final (listStart, listEnd) = across(
              tester.getRect(find.byType(SettingsSearchButton)),
            );
            expect((listStart, listEnd), (48, 328), reason: why);
          }
        }
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
