/// Settings as the app has it: the whole tree, on every device.
///
/// A new row needs no new test here, only one of its effect.
library;

import 'package:flutter/foundation.dart' show TargetPlatform;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;
import 'package:sky_core/sky_core.dart' show DeviceFacts, ExtensionSystem;
import 'package:sky_data/sky_data.dart' show ImportStep;
import 'package:sky_net/sky_net.dart' show ServerAddress;
import 'package:sky_test/sky_test.dart' show kFrameBudget, threadTime;
import 'package:skystream/app/settings/app_settings.dart';
import 'package:skystream/app/shell/import_news.dart'
    show importPartsLeftProvider;
import 'package:skystream/app/storage/app_caches.dart'
    show appCacheBytesProvider, appCachesProvider;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/extensions/debrid_answer.dart'
    show DebridProvider;
import 'package:skystream/common/extensions/debrid_settings.dart';
import 'package:skystream/common/extensions/extension_attention.dart';
import 'package:skystream/common/net/doh_watch.dart' show dohSilentProvider;
import 'package:skystream/common/player/player_row_facts.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/common/storage/app_cache.dart' show AppCaches;
import 'package:skystream/common/sync/server_in_use.dart'
    show skyStreamServerProvider;
import 'package:skystream/common/tracking/tracker.dart' show TrackerAccount;
import 'package:skystream/common/tracking/tracker_clients.dart';
import 'package:skystream/common/tracking/tracker_sessions.dart';
import 'package:skystream/common/tracking/trakt_providers.dart';
import 'package:skystream/common/updates/app_update.dart'
    show appUpdatesOfferedProvider;
import 'package:skystream/l10n/generated/app_localizations.dart';

import '../../support/new_engines.dart';
import '../../support/player_settings_store.dart';
import '../../support/settings_tree_check.dart';
import '../support/test_preferences.dart';

/// How debrid stands, as the test says.
final class _Debrid extends DebridStandingNotifier {
  @override
  DebridStanding build() => const DebridOff();

  void say(DebridStanding standing) => state = standing;
}

/// What waits for the person, as a test sets it.
final class _Waits extends ExtensionAttention {
  @override
  Map<ExtensionSystem, int> build() => const {};

  void put(Map<ExtensionSystem, int> waits) => state = waits;
}

void main() {
  // The device's language is read from the binding.
  TestWidgetsFlutterBinding.ensureInitialized();

  // A desktop's window does as it is told ("Stay on top").
  setUp(() {
    const window = MethodChannel('window_manager');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          ..setMockMethodCallHandler(window, (_) async => true);
    addTearDown(() => messenger.setMockMethodCallHandler(window, null));
  });

  /// What the app has on [device] with [platform], over what is [stored]. The
  /// screen of a phone or a tablet [turns] when it is asked to, or doesn't, as an
  /// iPad's. The player has the platform's engine, and [more] adds what not
  /// every engine has yet. One with [lowRam] hides what a device with more
  /// memory shows. The build has the four trackers' ids and TMDB's key, as the
  /// official one has, or is one [withoutIds]. Null for [offersSync] leaves it to
  /// the app. Of version 2 the import has [left] this behind.
  Future<ProviderContainer> over(
    DeviceClass device,
    TargetPlatform platform, {
    Map<String, Object> stored = const {},
    bool turns = true,
    bool lowRam = false,
    bool withoutIds = false,
    bool more = false,
    bool? offersUpdates,
    bool? offersSync = false,
    Set<ImportStep> left = const {},
  }) async {
    final id = withoutIds ? '' : 'an-id';
    final facts = DeviceFacts(
      isTv: device == DeviceClass.tv,
      isDesktopOs: device == DeviceClass.desktop,
      osLowRamFlag: lowRam,
      is32BitUserland: false,
      totalRamMb: 4096,
    );
    return ProviderContainer.test(
      overrides: [
        preferencesProvider.overrideWithValue(
          // As v3 leaves it, so that nothing of v2's is looked for.
          await testPreferences({'doh_enabled': false, ...stored}),
        ),
        ...playerSettingsInPreferences,
        deviceFactsProvider.overrideWithValue(facts),
        // The app's own ask the platform for their folders.
        appCachesProvider.overrideWithValue(AppCaches(const [])),
        traktClientIdProvider.overrideWithValue(id),
        traktClientSecretProvider.overrideWithValue(id),
        simklClientIdProvider.overrideWithValue(id),
        malClientIdProvider.overrideWithValue(id),
        aniListClientIdProvider.overrideWithValue(id),
        tmdbAccountKeyProvider.overrideWithValue(id),
        if (offersUpdates != null)
          appUpdatesOfferedProvider.overrideWithValue(offersUpdates),
        if (offersSync != null)
          skyStreamServerProvider.overrideWithValue(
            offersSync ? ServerAddress.of('https://ours.example') : null,
          ),
        // What a sign-in is like is read from the database.
        trackerAccountProvider.overrideWith(
          (_, _) => TrackerAccount.notConnected,
        ),
        importPartsLeftProvider.overrideWith((_) async => left),
        extensionAttentionProvider.overrideWith(_Waits.new),
        debridStandingProvider.overrideWith(_Debrid.new),
        playerRowFactsProvider.overrideWithValue(
          PlayerRowFacts.of(
            more
                ? newEngineOn(platform)
                      .copyWith(seekPreviews: true, stats: true)
                : newEngineOn(platform),
            facts,
            platform,
            turns: turns,
          ),
        ),
      ],
    );
  }

  test('has no fault, whatever is picked', () async {
    expect(await settingsTreeFaults(appSettings, over), isEmpty);
  });

  // Two tests, each with its own time: together they ran out of it on a busy
  // computer.
  for (final more in [false, true]) {
    test('has no fault with little memory, on an engine that can do '
        '${more ? 'all' : 'the least'}', () async {
      expect(
        await settingsTreeFaults(
          appSettings,
          (device, platform) =>
              over(device, platform, lowRam: true, more: more),
        ),
        isEmpty,
      );
    });
  }

  test('has no fault over stored values that are no option', () async {
    expect(
      await settingsTreeFaults(
        appSettings,
        (device, platform) => over(
          device,
          platform,
          turns: false,
          stored: {
            'language': 'tlh',
            'default_home_screen': '/settings',
            'player_seek_duration': 45,
            'player_buffer_override_mb': 96,
            'player_default_resize': 'Crop',
            'player_max_volume': 135,
            'player_sub_size': 17.5,
            'player_sub_color': 0xFFFF8800,
            'player_sub_bg': 0xFF123456,
            'player_sub_bg_opacity': 0.35,
            'player_sub_raise': 0.07,
            'player_subtitle_language': 'tlh',
            'player_sub_text_opacity': 0.6,
            'player_sub_encoding': 'Windows-874',
          },
        ),
      ),
      isEmpty,
    );
  });

  test('has these sections, the same on every device', () async {
    for (final (device, platform) in settingsDevices) {
      final container = await over(device, platform);
      expect(
        [
          for (final section in appSettings.shown(
            ContainerSettingsScope(
              container,
              device: device,
              platform: platform,
            ),
          ))
            section.id,
        ],
        [
          'general',
          'player',
          'subtitles',
          'profiles',
          'accounts',
          'backup',
          'remote',
          'integrations',
          'network',
          'skystream',
          'cloudstream',
          'nuvio',
          'stremio',
          'app',
          'about',
        ],
        reason: '$device, $platform',
      );
    }
  });

  test('names the sync under Backup & sync where the build has one', () async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    for (final (offersSync, line) in [
      (false, 'Save your data to a file, or bring it back'),
      (true, 'Your data on all your devices, or in a file'),
    ]) {
      final scope = ContainerSettingsScope(
        await over(
          DeviceClass.phone,
          TargetPlatform.android,
          offersSync: offersSync,
        ),
      );
      final section = appSettings
          .shown(scope)
          .singleWhere((section) => section.id == 'backup');
      expect(section.line(l10n, scope), line);
    }
  });

  // `SKYSTREAM_SERVER` is empty in a test, as in a build of somebody else's: what
  // the app itself makes of that is asked here.
  test('a build without a server offers neither the sync nor a party, on a '
      'page or in the search', () async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    for (final (device, platform) in settingsDevices) {
      final scope = ContainerSettingsScope(
        await over(device, platform, offersSync: null),
        device: device,
        platform: platform,
      );
      final search = SettingsSearch(
        appSettings,
        scope,
        l10n: l10n,
        english: l10n,
      );
      List<String> found(String words) => [
        for (final hit in search.find(words)) hit.title,
      ];
      final on = '$device, $platform';
      // The page's own name, which has the backup too.
      expect(found('sync'), ['Backup & sync'], reason: on);
      for (final words in [
        'party',
        'join with a code',
        'enter a code',
        'add a device',
      ]) {
        expect(found(words), isEmpty, reason: '"$words", $on');
      }
    }
    // The words are the right ones: with a server they find it.
    final withOne = SettingsSearch(
      appSettings,
      ContainerSettingsScope(
        await over(DeviceClass.phone, TargetPlatform.android, offersSync: true),
      ),
      l10n: l10n,
      english: l10n,
    );
    expect(withOne.find('enter a code'), isNotEmpty);
  });

  test('says of an extension system what is on its page, or that it is off, as '
      'soon as it is asked', () async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    Future<Map<String, String>> lines(Map<String, Object> stored) async {
      final scope = ContainerSettingsScope(
        await over(DeviceClass.phone, TargetPlatform.android, stored: stored),
      );
      return {
        for (final section in appSettings.shown(scope))
          if (ExtensionSystem.values.any((s) => s.name == section.id))
            section.id: section.line(l10n, scope),
      };
    }

    const all = {
      'skystream': 'Repositories and their extensions',
      'cloudstream': 'Repositories and their extensions · Beta',
      'nuvio': 'Scrapers that find sources',
      'stremio': 'Catalogs, sources and subtitles',
    };
    expect(await lines(const {}), all);
    expect(
      await lines(const {'cloudstream_enabled': false, 'nuvio_enabled': false}),
      {...all, 'cloudstream': 'Off · Beta', 'nuvio': 'Off'},
    );
  });

  test(
    'says how much of an extension system waits for the person, and that '
    "debrid's code does on Accounts, and marks them for the list beside a page",
    () async {
      final l10n = lookupAppLocalizations(const Locale('en'));
      final container = await over(DeviceClass.phone, TargetPlatform.android);
      final scope = ContainerSettingsScope(container);
      Map<String, (String, int)> marked() => {
        for (final section in appSettings.shown(scope))
          if (section.attention?.call(scope) case final count? when count > 0)
            section.id: (section.line(l10n, scope), count),
      };

      expect(marked(), isEmpty);
      (container.read(extensionAttentionProvider.notifier) as _Waits).put({
        ExtensionSystem.skystream: 1,
        ExtensionSystem.cloudstream: 3,
      });
      expect(marked(), {
        'skystream': ('1 needs attention', 1),
        'cloudstream': ('3 need attention · Beta', 3),
      });

      (container.read(extensionAttentionProvider.notifier) as _Waits).put(
        const {},
      );
      final debrid = container.read(debridStandingProvider.notifier) as _Debrid;
      for (final (standing, isMarked) in [
        (const DebridOn(premium: false), false),
        (const DebridUnreadable(wasSetUp: true), false),
        (const DebridRefused(DebridProvider.torBox), true),
        (const DebridConnected(DebridProvider.torBox), false),
      ]) {
        debrid.say(standing);
        expect(marked(), {
          if (isMarked) 'accounts': ('1 needs attention', 1),
        }, reason: '${standing.runtimeType}');
      }
    },
  );

  test('lets a search find each of its rows by its title', () async {
    final english = lookupAppLocalizations(const Locale('en'));
    final kannada = lookupAppLocalizations(const Locale('kn'));
    for (final (device, platform) in settingsDevices) {
      final scope = ContainerSettingsScope(
        await over(device, platform, stored: const {'doh_enabled': true}),
        device: device,
        platform: platform,
      );
      final search = SettingsSearch(
        appSettings,
        scope,
        l10n: kannada,
        english: english,
      );
      void look(SettingsPageSpec page, SettingsPlace place) {
        for (final group in page.shown(scope)) {
          for (final row in group.rows) {
            final below = row is PageRow
                ? SettingsPlace.tryParse('$place/${row.page.id}')!
                : null;
            for (final l10n in [english, kannada]) {
              expect(
                search
                    .find(row.title(l10n))
                    .where(
                      (hit) =>
                          hit.place == (below ?? place) &&
                          hit.row == (below == null ? row.id : null),
                    ),
                hasLength(1),
                reason: '${row.id} on $device, $platform',
              );
            }
            if (row is PageRow) look(row.page, below!);
          }
        }
      }

      for (final section in appSettings.shown(scope)) {
        look(section.page, SettingsPlace.tryParse(section.id)!);
      }
    }
  });

  test(
    'lets a search find what a line that changes says of its row, and what a '
    'page draws itself',
    () async {
      final english = lookupAppLocalizations(const Locale('en'));
      final search = SettingsSearch(
        appSettings,
        ContainerSettingsScope(
          await over(
            DeviceClass.phone,
            TargetPlatform.android,
            stored: const {'nuvio_enabled': false},
          ),
        ),
        l10n: english,
        english: english,
      );
      for (final (words, place, row) in [
        (english.settingsNuvioLine, 'nuvio', null),
        (english.settingsSkystreamLine, 'skystream', null),
        (english.settingsSkystreamLine, 'cloudstream', null),
        (english.cloudStreamExtensionsSubtitle, 'cloudstream', null),
        ('cs3', 'cloudstream', null),
        (english.settingsWatchHistoryOn, 'general', 'general.watch-history'),
        (english.settingsMaximumVolumeHelp, 'player', 'player.maximum-volume'),
        (english.settingsStremioLine, 'stremio', null),
        (english.accountSectionLine, 'accounts', null),
        (english.debrid, 'accounts', 'accounts.debrid'),
        (english.debridAbout, 'accounts', 'accounts.debrid'),
        ('real-debrid', 'accounts', 'accounts.debrid'),
        ('AllDebrid', 'accounts', 'accounts.debrid'),
        ('torbox', 'accounts', 'accounts.debrid'),
      ]) {
        expect(
          [for (final hit in search.find(words)) ('${hit.place}', hit.row)],
          contains((place, row)),
          reason: words,
        );
      }
    },
  );

  test(
    'a search counts no cache and asks no service, and a letter costs little '
    'after the first',
    () async {
      final container = await over(
        DeviceClass.phone,
        TargetPlatform.android,
        stored: const {'doh_enabled': true},
      );
      final search = SettingsSearch(
        appSettings,
        ContainerSettingsScope(container),
        l10n: lookupAppLocalizations(const Locale('kn')),
        english: lookupAppLocalizations(const Locale('en')),
      );
      final first = threadTime(() => search.find('d'));
      expect(search.find('storage'), isNotEmpty);
      expect(container.read(appCacheBytesProvider.exists), isFalse);
      expect(container.read(dohSilentProvider.exists), isFalse);

      // What there is to find is folded once, not at each letter.
      final letters = threadTime(() {
        for (final typed in ['dn', 'dns', 's', 'su', 'sub', 'z', 'c', 'co']) {
          search.find(typed);
        }
      });
      printOnFailure('first $first, the next eight $letters');
      expect(letters, lessThan(kFrameBudget));
    },
  );

  test('has these rows step on a TV, and the others open their options there', () {
    final stepped = <String, OnTv>{};
    void look(SettingsPageSpec page) {
      for (final group in page.groups) {
        for (final row in group.rows) {
          switch (row) {
            case PageRow(:final page):
              look(page);
            case ChoiceRow(:final onTv) when onTv != OnTv.panel:
              stepped[row.id] = onTv;
            case _:
          }
        }
      }
    }

    for (final group in appSettings.groups) {
      for (final section in group) {
        look(section.page);
      }
    }
    // Those on a scale stop at its ends, those without an order go round (plan
    // 6B, Ruling 6B-R5).
    expect(stepped, {
      'player.seek-duration': OnTv.steps,
      'subtitles.colour': OnTv.loop,
      'subtitles.background': OnTv.loop,
      'subtitles.outline': OnTv.steps,
      'subtitles.position': OnTv.steps,
      'subtitles.font': OnTv.loop,
      'subtitles.text-opacity': OnTv.steps,
      'subtitles.encoding': OnTv.loop,
      'network.parallel-downloads': OnTv.steps,
      'network.download-connections': OnTv.steps,
    });
  });

  test('has these rows on each device', () async {
    for (final (device, platform) in settingsDevices) {
      final container = await over(
        device,
        platform,
        // With what a switch hides while it is off.
        stored: const {'doh_enabled': true},
      );
      final scope = ContainerSettingsScope(
        container,
        device: device,
        platform: platform,
      );
      List<String> rowsOf(String place) => [
        for (final group
            in appSettings
                .page(SettingsPlace.tryParse(place)!, scope)!
                .shown(scope))
          for (final row in group.rows) row.id,
      ];
      final where = '$device, $platform';
      expect(rowsOf('general'), [
        'general.language',
        'general.default-home-screen',
        'general.for-you',
        'general.watch-history',
        if (device == DeviceClass.desktop) ...[
          'general.full-screen',
          'general.stay-on-top',
        ],
      ], reason: where);
      final touch = device == DeviceClass.phone || device == DeviceClass.tablet;
      final tv = device == DeviceClass.tv;
      final android = platform == TargetPlatform.android;
      final apple =
          platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
      final mpv = !android && !apple;
      expect(rowsOf('player'), [
        'player.default-player',
        if (touch) ...[
          'player.left-gesture',
          'player.right-gesture',
          'player.double-tap',
          'player.swipe-seek',
        ],
        'player.seek-duration',
        if (!apple) 'player.network-buffer',
        'player.buffer-length',
        'player.resize-mode',
        'player.audio-language',
        'player.autoplay-next',
        'player.skip-filler',
        if (android) 'player.decoder',
        if (mpv) 'player.hardware-decoder',
        if (!apple) 'player.maximum-volume',
        'player.night-mode',
        if (android && tv) 'player.audio-passthrough',
        if (touch) 'player.background-audio',
        'player.quality-unmetered',
        'player.quality-metered',
        'player.quality-filter',
        'player.controls',
        if (mpv) ...['player.tone-mapping', 'player.deinterlace'],
      ], reason: where);
      expect(rowsOf('player/controls'), [
        if (!tv) 'player.show-volume',
        if (!tv && !mpv) 'player.show-pip',
        'player.show-resize',
        if (touch) 'player.show-rotate',
        'player.show-speed',
        'player.show-episodes',
      ], reason: where);
      expect(rowsOf('subtitles'), [
        'subtitles.default',
        'subtitles.language',
        'subtitles.size',
        'subtitles.colour',
        'subtitles.background',
        'subtitles.background-opacity',
        'subtitles.outline',
        'subtitles.position',
        'subtitles.bold',
        'subtitles.font',
        'subtitles.text-opacity',
        'subtitles.encoding',
        'subtitles.reset',
      ], reason: where);
      expect(rowsOf('accounts'), [
        'accounts.open-subtitles',
        'accounts.subdl',
        'accounts.subsource',
        'accounts.trakt',
        'accounts.simkl',
        'accounts.mal',
        'accounts.anilist',
        'accounts.tmdb',
        'accounts.debrid',
        // Discord's own app is on computers.
        if (device == DeviceClass.desktop) 'accounts.discord-status',
      ], reason: where);
      expect(rowsOf('integrations'), [
        'integrations.tmdb',
        'integrations.introdb',
      ], reason: where);
      expect(rowsOf('network'), [
        'network.dns',
        'network.dns-service',
        'network.github-proxy',
        // iOS loads by its own rules and into the app's own folder (plan 5B).
        if (platform != TargetPlatform.iOS) ...[
          'network.download-folder',
          'network.parallel-downloads',
          'network.download-connections',
        ],
      ], reason: where);
      // 'app.import-again' stands there only while something of version 2 is
      // missing.
      expect(rowsOf('app'), [
        'app.clear-cache',
        'app.reset-data',
        'app.factory-reset',
        'app.developer',
        if (mpv) 'app.player-stats',
      ], reason: where);
      expect(rowsOf('about'), [
        'about.developer',
        'about.discord',
        'about.telegram',
        'about.licences',
        'about.updates',
        'about.version',
      ], reason: where);
    }
  });

  test('has a row first of all under App data while something of version 2 is '
      'missing', () async {
    for (final (left, isThere) in [
      (const {ImportStep.library}, true),
      (const <ImportStep>{}, false),
    ]) {
      final container = await over(
        DeviceClass.tv,
        TargetPlatform.android,
        left: left,
      );
      container.listen(importPartsLeftProvider, (_, _) {});
      await container.read(importPartsLeftProvider.future);
      final scope = ContainerSettingsScope(container, device: DeviceClass.tv);
      final rows = [
        for (final group
            in appSettings
                .page(SettingsPlace.tryParse('app')!, scope)!
                .shown(scope))
          ...group.rows,
      ];
      expect(rows.first.id, isThere ? 'app.import-again' : 'app.clear-cache');
    }
  });

  test("a build without the trackers' ids offers none of them", () async {
    final scope = ContainerSettingsScope(
      await over(DeviceClass.phone, TargetPlatform.android, withoutIds: true),
    );
    final accounts = appSettings.page(
      SettingsPlace.tryParse('accounts')!,
      scope,
    )!;
    expect(
      [for (final group in accounts.shown(scope)) group.id],
      ['subtitle-services', 'debrid'],
    );
  });

  test(
    'a copy that a packager keeps up to date has no row for updates',
    () async {
      Future<List<String>> about({required bool offersUpdates}) async {
        final scope = ContainerSettingsScope(
          await over(
            DeviceClass.desktop,
            TargetPlatform.linux,
            offersUpdates: offersUpdates,
          ),
          device: DeviceClass.desktop,
          platform: TargetPlatform.linux,
        );
        final page = appSettings.page(SettingsPlace.tryParse('about')!, scope)!;
        return [
          for (final group in page.shown(scope))
            for (final row in group.rows) row.id,
        ];
      }

      expect(await about(offersUpdates: true), contains('about.updates'));
      expect(
        await about(offersUpdates: false),
        isNot(contains('about.updates')),
      );
    },
  );

  test("has the player's rows by what each engine can do", () async {
    final l10n = lookupAppLocalizations(const Locale('en'));
    List<String?> captionsOfSubtitles(SettingsScope scope) => [
      for (final group
          in appSettings
              .page(SettingsPlace.tryParse('subtitles')!, scope)!
              .shown(scope))
        group.title?.call(l10n),
    ];
    for (final (device, platform) in settingsDevices) {
      final scope = ContainerSettingsScope(
        await over(device, platform, lowRam: true),
        device: device,
        platform: platform,
      );
      Map<String, SettingsRow> rowsOf(String place) => {
        for (final group
            in appSettings
                .page(SettingsPlace.tryParse(place)!, scope)!
                .shown(scope))
          for (final row in group.rows) row.id: row,
      };
      final where = '$device, $platform';
      final apple =
          platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
      final player = rowsOf('player');
      final android = platform == TargetPlatform.android;
      final touch = device == DeviceClass.phone || device == DeviceClass.tablet;
      const elsewhere = {
        'player.default-player',
        'player.left-gesture',
        'player.right-gesture',
        'player.double-tap',
        'player.swipe-seek',
        'player.seek-duration',
        'player.resize-mode',
        'player.audio-language',
        'player.autoplay-next',
        'player.skip-filler',
        'player.quality-unmetered',
        'player.quality-metered',
        'player.quality-filter',
        'player.controls',
      };
      expect(
        [
          for (final id in player.keys)
            if (!elsewhere.contains(id)) id,
        ],
        [
          if (!apple) 'player.network-buffer',
          'player.buffer-length',
          if (android) 'player.decoder',
          if (!apple && !android) 'player.hardware-decoder',
          if (!apple) 'player.maximum-volume',
          'player.night-mode',
          if (android && device == DeviceClass.tv) 'player.audio-passthrough',
          if (touch) 'player.background-audio',
          if (!apple && !android) ...[
            'player.tone-mapping',
            'player.deinterlace',
          ],
        ],
        reason: where,
      );
      final lengths = player['player.buffer-length']! as ChoiceRow<int?>;
      expect(
        [
          for (final option in lengths.options)
            if (option.isShown(scope)) option.value,
        ],
        [null, 60, 120, 300, 600, if (!apple) 1800],
        reason: where,
      );
      if (player['player.network-buffer'] case final ChoiceRow<int?> buffer) {
        expect(
          [
            for (final option in buffer.options)
              if (option.isShown(scope)) option.label(l10n),
          ],
          ['Auto (recommended)', '64 MB', '128 MB'],
          reason: where,
        );
      }
      final controls = rowsOf('player/controls');
      final tv = device == DeviceClass.tv;
      expect(
        (
          controls.containsKey('player.show-volume'),
          controls.containsKey('player.show-pip'),
        ),
        (!tv, !tv && (apple || platform == TargetPlatform.android)),
        reason: where,
      );
      // Each engine can change all that a row of Settings changes.
      expect(rowsOf('subtitles'), hasLength(13), reason: where);
      expect(captionsOfSubtitles(scope), [null, 'Appearance', null, null]);
    }
  });

  test("has a row for an engine's pictures over the seek bar, and for its "
      'numbers', () async {
    for (final (device, platform) in settingsDevices) {
      for (final more in [false, true]) {
        final scope = ContainerSettingsScope(
          await over(device, platform, more: more),
          device: device,
          platform: platform,
        );
        bool has(String place, String id) => appSettings
            .page(SettingsPlace.tryParse(place)!, scope)!
            .shown(scope)
            .any((group) => group.rows.any((row) => row.id == id));
        final touch =
            device == DeviceClass.phone || device == DeviceClass.tablet;
        final mpv =
            platform == TargetPlatform.windows ||
            platform == TargetPlatform.linux;
        final where = '$device, $platform, more $more';
        expect(
          has('player', 'player.seek-pictures'),
          more && touch,
          reason: where,
        );
        expect(has('app', 'app.player-stats'), more || mpv, reason: where);
      }
    }
  });
}
