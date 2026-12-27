/// App Data: "Clear cache", what its row says of the size, the question, and what
/// comes of a yes (plan 6F, Task 6F-2b); and the question before Reset Data
/// (6F-8b). What each cache empties, and what a reset clears, is
/// test/app/storage/'s and the owners' own.
library;

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton, NfRow, NfToastHost;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/in_memory.dart' show InMemoryProfileStore;
import 'package:sky_data/sky_data.dart' show ImportStep, Preferences, Profile;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/profiles/profiles.dart';
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/common/storage/app_cache.dart';
import 'package:skystream/common/sync/sync.dart' show SyncState, syncProvider;
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart';
import '../../support/settings_fakes.dart';
import '../../support/test_logging.dart';
import '../sync/support/stand_in_sync.dart';

final _l10n = AppLocalizationsEn();

const _title = 'Clear image and video cache';
const _says = 'Frees up storage used by cached images and videos';

/// A cache of [size] bytes, which holds a clear back until [gate] opens.
final class _Cache implements AppCache {
  int size = 214 * 1000 * 1000;
  int cleared = 0;
  bool stuck = false;
  Completer<void>? gate;

  @override
  String get id => 'a-cache';

  @override
  Future<int> bytes() async => size;

  @override
  Future<void> clear() async {
    cleared++;
    await gate?.future;
    if (stuck) throw StateError('in use');
    size = 0;
  }
}

void main() {
  late _Cache cache;

  /// How often the size was asked for, and what a count gives.
  late int counted;
  late FutureOr<int> Function() count;

  setUp(() {
    cache = _Cache();
    counted = 0;
    count = () => cache.size;
  });

  final caches = Provider<AppCaches>((_) => AppCaches([cache]));
  final size = FutureProvider.autoDispose<int>((_) async {
    counted++;
    return count();
  }, retry: (_, _) => null);

  Future<void> pump(
    WidgetTester tester, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
  }) async {
    final at = SettingsPlace.tryParse('app')!;
    final tree = SettingsTree([
      [
        fakeSection('app', [clearCacheRow(caches: caches, size: size)]),
      ],
    ]);
    await pumpAppScreen(
      tester,
      preset.isTv
          ? SettingsScreen(
              tree: tree,
              open: at,
              twoPanes: true,
              onGo: (_) {},
              note: SettingsNote()..leave(at),
            )
          : SettingsPlacePage(tree: tree, place: at, onGo: (_) {}),
      preset: preset,
      around: (navigator) => NfToastHost(
        suppressed: const AlwaysStoppedAnimation<bool>(false),
        child: navigator,
      ),
    );
    await tester.pumpAndSettle();
  }

  final row = find.widgetWithText(NfRow, _title);
  String? line(WidgetTester tester) => tester.widget<NfRow>(row).line;
  Future<void> answer(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(NfButton, label));
    await tester.pumpAndSettle();
  }

  group('the size', () {
    testWidgets('stands behind what the row is for once it is counted', (
      tester,
    ) async {
      final later = Completer<int>();
      count = () => later.future;
      await pump(tester);
      expect(line(tester), '$_says · Calculating…');
      later.complete(1900 * 1000 * 1000);
      await tester.pumpAndSettle();
      expect(line(tester), '$_says · 1.9 GB');
      expect(counted, 1);
    });

    testWidgets('is said when it is nothing', (tester) async {
      count = () => 0;
      await pump(tester);
      expect(line(tester), '$_says · 0 MB');
    });

    testWidgets('is left out when it cannot be counted, and the row clears '
        'all the same', (tester) async {
      count = () => throw StateError('no database');
      await pump(tester);
      expect(line(tester), _says);
      await tester.tap(row);
      await tester.pumpAndSettle();
      await answer(tester, _l10n.clearCacheNow);
      expect(cache.cleared, 1);
      expect(find.text('Cache cleared'), findsOneWidget);
    });
  });

  testWidgets('asks first, and Cancel changes nothing', (tester) async {
    await pump(tester);
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('Clear cache?'), findsOneWidget);
    await answer(tester, 'Cancel');
    expect(cache.cleared, 0);
    expect(counted, 1);
  });

  testWidgets('empties the caches, says so, and counts again', (tester) async {
    await pump(tester);
    expect(line(tester), '$_says · 214 MB');
    await tester.tap(row);
    await tester.pumpAndSettle();
    await answer(tester, _l10n.clearCacheNow);
    expect(cache.cleared, 1);
    expect(find.text('Cache cleared'), findsOneWidget);
    expect(line(tester), '$_says · 0 MB');
    expect(counted, 2);
  });

  testLogging('says so when something stays', (tester) async {
    cache.stuck = true;
    await pump(tester);
    await tester.tap(row);
    await tester.pumpAndSettle();
    await answer(tester, _l10n.clearCacheNow);
    expect(find.text("Some of the cache couldn't be cleared."), findsOneWidget);
    expect(line(tester), '$_says · 214 MB');
  });

  testWidgets('goes on when the page is left, and still says how it ended', (
    tester,
  ) async {
    cache.gate = Completer<void>();
    final shown = ValueNotifier<bool>(true);
    addTearDown(shown.dispose);
    final tree = SettingsTree([
      [
        fakeSection('app', [clearCacheRow(caches: caches, size: size)]),
      ],
    ]);
    await pumpAppScreen(
      tester,
      ValueListenableBuilder(
        valueListenable: shown,
        builder: (_, on, _) => on
            ? SettingsPlacePage(
                tree: tree,
                place: SettingsPlace.tryParse('app')!,
                onGo: (_) {},
              )
            : const SizedBox(),
      ),
      preset: FormFactorPreset.phonePortrait,
      around: (navigator) => NfToastHost(
        suppressed: const AlwaysStoppedAnimation<bool>(false),
        child: navigator,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(NfButton, _l10n.clearCacheNow));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    shown.value = false;
    await tester.pumpAndSettle();
    expect(row, findsNothing);
    cache.gate!.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Cache cleared'), findsOneWidget);
  });

  testWidgets('on a TV the question starts on Cancel, and the row has the '
      'focus again', (tester) async {
    await pump(tester, preset: FormFactorPreset.tv);
    expectFocus('settings-app.clear-cache');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expectFocus('confirm.cancel');
    await press(tester, 'O');
    await tester.pumpAndSettle();
    expect(cache.cleared, 0);
    expectFocus('settings-app.clear-cache');
  });

  group('What of version 2 is missing', () {
    Future<List<String>> pumpWith(
      WidgetTester tester,
      Future<Set<ImportStep>> Function() left,
    ) async {
      final asked = <String>[];
      final tree = SettingsTree([
        [
          fakeSection('app', [
            importAgainRow(
              left: FutureProvider.autoDispose(
                (_) => left(),
                retry: (_, _) => null,
              ),
              ask: (_, _) async => asked.add('asked'),
            ),
            clearCacheRow(caches: caches, size: size),
          ]),
        ],
      ]);
      await pumpAppScreen(
        tester,
        SettingsPlacePage(
          tree: tree,
          place: SettingsPlace.tryParse('app')!,
          onGo: (_) {},
        ),
        preset: FormFactorPreset.phonePortrait,
      );
      await tester.pumpAndSettle();
      return asked;
    }

    final row = find.widgetWithText(NfRow, _l10n.importNewsTitle);

    testWidgets('is named, in the order of the import, and a press asks', (
      tester,
    ) async {
      final asked = await pumpWith(
        tester,
        () async => {ImportStep.downloads, ImportStep.history},
      );
      expect(tester.widget<NfRow>(row).line, 'Watch history · Downloads');
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(asked, ['asked']);
    });

    for (final (what, left) in <(String, Future<Set<ImportStep>> Function())>[
      ('nothing is missing', () async => const {}),
      ('nobody can say it', () async => throw StateError('no database')),
    ]) {
      testWidgets('has no row while $what', (tester) async {
        await pumpWith(tester, left);
        expect(row, findsNothing);
        expect(find.widgetWithText(NfRow, _title), findsOneWidget);
      });
    }
  });

  group('Reset Data', () {
    late List<Locale> cleared;
    late Preferences settings;

    setUp(() async => settings = await testPreferences());

    Future<void> pumpReset(
      WidgetTester tester, {
      FormFactorPreset preset = FormFactorPreset.phonePortrait,
      Locale locale = const Locale('en'),
      List<Profile> profiles = const [
        Profile(id: Profile.firstId, position: 0),
      ],
      StandInSync? sync,
    }) async {
      cleared = [];
      final at = SettingsPlace.tryParse('app')!;
      final tree = SettingsTree([
        [
          fakeSection('app', [
            resetDataRow(
              clear: (_, locale) async {
                cleared.add(locale);
                sync?.asked.add('clear');
              },
            ),
          ]),
        ],
      ]);
      await pumpAppScreen(
        tester,
        preset.isTv
            ? SettingsScreen(
                tree: tree,
                open: at,
                twoPanes: true,
                onGo: (_) {},
                note: SettingsNote()..leave(at),
              )
            : SettingsPlacePage(tree: tree, place: at, onGo: (_) {}),
        preset: preset,
        locale: locale,
        overrides: [
          preferencesProvider.overrideWithValue(settings),
          deviceFactsProvider.overrideWithValue(
            const DeviceFacts(
              isTv: false,
              isDesktopOs: false,
              osLowRamFlag: false,
              is32BitUserland: false,
              totalRamMb: 4096,
            ),
          ),
          profileStoreProvider.overrideWithValue(
            InMemoryProfileStore(profiles: profiles),
          ),
          if (sync != null) syncProvider.overrideWith(() => sync),
        ],
      );
      // As the app has read them long before anybody comes here.
      ProviderScope.containerOf(tester.element(find.byType(NfRow).first))
          .listen(profilesProvider, (_, _) {});
      await tester.pumpAndSettle();
    }

    testWidgets('says what goes and what stays, and does it after a yes', (
      tester,
    ) async {
      await pumpReset(tester);
      final row = find.widgetWithText(NfRow, _l10n.resetDataKeepExtensions);
      expect(tester.widget<NfRow>(row).danger, isTrue);
      await tester.tap(row);
      await tester.pumpAndSettle();
      expect(find.text(_l10n.resetDataDialogTitle), findsOneWidget);
      expect(
        find.text(
          '${_l10n.resetDataDialogContent}\n\nDownloads and your tracker and '
          'debrid sign-ins stay. Subtitle accounts and your own API keys go.',
        ),
        findsOneWidget,
      );
      await answer(tester, 'Cancel');
      expect(cleared, isEmpty);

      await tester.tap(row);
      await tester.pumpAndSettle();
      await answer(tester, 'Reset');
      expect(cleared, [const Locale('en')]);
    });

    testWidgets('says that the other profiles go, where there are any', (
      tester,
    ) async {
      await pumpReset(
        tester,
        profiles: const [
          Profile(id: Profile.firstId, position: 0),
          Profile(id: '0123456789abcdef0123456789abcdef', position: 1),
        ],
      );
      await tester.tap(find.byType(NfRow));
      await tester.pumpAndSettle();
      expect(find.textContaining(_l10n.profilesResetOthers), findsOneWidget);
    });

    for (final isShut in [false, true]) {
      testLogging('ends the sync first, and goes on '
          '${isShut ? 'where that fails' : 'then'}', (tester) async {
        final sync = StandInSync(
          SyncState(isOn: true, others: [madeUpDevice('Made-up TV')]),
        )..isFull = isShut;
        await pumpReset(tester, sync: sync);
        await tester.tap(find.byType(NfRow));
        await tester.pumpAndSettle();
        expect(
          find.textContaining(_l10n.settingsResetEndsSync),
          findsOneWidget,
        );
        await answer(tester, 'Reset');
        expect(sync.asked, ['end here', 'clear']);
      });
    }

    testWidgets('says nothing of a sync that is off, or alone', (tester) async {
      for (final (isOn, asked) in [
        (false, ['clear']),
        (true, ['end here', 'clear']),
      ]) {
        final sync = StandInSync(SyncState(isOn: isOn));
        await pumpReset(tester, sync: sync);
        await tester.tap(find.byType(NfRow));
        await tester.pumpAndSettle();
        expect(find.textContaining('Sync ends'), findsNothing);
        await answer(tester, 'Reset');
        expect(sync.asked, asked);
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('hands on the language that is read', (tester) async {
      await pumpReset(tester, locale: const Locale('hi'));
      await tester.tap(find.byType(NfRow));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(NfButton).last);
      await tester.pumpAndSettle();
      expect(cleared, [const Locale('hi')]);
    });

    testWidgets('on a TV the question starts on Cancel', (tester) async {
      await pumpReset(tester, preset: FormFactorPreset.tv);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expectFocus('confirm.cancel');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(cleared, isEmpty);
      expectFocus('settings-app.reset-data');
    });
  });

  testWidgets('Factory Reset is red, says what goes, and asks', (tester) async {
    var asked = 0;
    await pumpAppScreen(
      tester,
      SettingsPlacePage(
        tree: SettingsTree([
          [
            fakeSection('app', [factoryResetRow(ask: (_, _) async => asked++)]),
          ],
        ]),
        place: SettingsPlace.tryParse('app')!,
        onGo: (_) {},
      ),
      preset: FormFactorPreset.phonePortrait,
    );
    await tester.pumpAndSettle();
    final row = find.widgetWithText(NfRow, _l10n.factoryReset);
    expect(tester.widget<NfRow>(row).danger, isTrue);
    expect(
      find.text('Delete all data, settings, and extensions'),
      findsOneWidget,
    );
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(asked, 1);
  });
}
