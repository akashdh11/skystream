/// The rows for downloads in Settings > Network: what they say and offer, that
/// iOS has none of them, and that a new folder is tried before it is kept (plan
/// 5B, R22). How a folder is tried is
/// test/common/downloads/download_folder_test.dart's.
library;

import 'dart:async';

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show DeviceClass, NfButton, NfToastHost;
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_data/sky_data.dart' show Preferences;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press;
import 'package:skystream/common/data/data_providers.dart'
    show preferencesProvider;
import 'package:skystream/common/device/device_facts_provider.dart'
    show deviceFactsProvider;
import 'package:skystream/common/downloads/download_folder.dart';
import 'package:skystream/common/downloads/folder_chooser.dart'
    show folderChooserProvider;
import 'package:skystream/common/settings/settings.dart';
import 'package:skystream/features/settings/settings.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../app/support/test_preferences.dart';
import '../../support/app_golden.dart';
import '../../support/settings_tree_check.dart' show ContainerSettingsScope;
import '../../support/test_logging.dart';

final _l10n = AppLocalizationsEn();

const _key = 'download_directory';
const _usual = "This device's Downloads folder";

/// The person at the system's window, and the drives they choose from.
class _Person implements DownloadFolder {
  /// What they choose, one after the other: null is Cancel.
  final choices = <Object?>[];

  /// What comes of trying each folder.
  final answers = <String, Completer<FolderAnswer>>{};
  final tried = <String>[];

  Future<String?> choose({required String title}) async {
    final choice = choices.removeAt(0);
    if (choice is Exception) throw choice;
    return choice as String?;
  }

  void says(String folder, FolderAnswer answer) =>
      (answers[folder] ??= Completer()).complete(answer);

  @override
  Future<FolderAnswer> tryOut(String folder) {
    tried.add(folder);
    return (answers[folder] ??= Completer()).future;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DeviceFacts _facts({bool isTv = false, bool isLowOnMemory = false}) =>
    DeviceFacts(
      isTv: isTv,
      isDesktopOs: false,
      osLowRamFlag: isLowOnMemory,
      is32BitUserland: false,
      totalRamMb: isLowOnMemory ? 1024 : 4096,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppTestFonts);

  late Preferences prefs;
  final rows = <SettingsRow>[
    downloadFolderRow,
    parallelDownloadsRow,
    downloadConnectionsRow,
  ];

  group('The rows', () {
    Future<ContainerSettingsScope> open(
      Map<String, Object> stored, {
      TargetPlatform platform = TargetPlatform.android,
      DeviceClass device = DeviceClass.phone,
      bool isLowOnMemory = false,
    }) async {
      prefs = await testPreferences(stored);
      return ContainerSettingsScope(
        ProviderContainer.test(
          overrides: [
            preferencesProvider.overrideWithValue(prefs),
            deviceFactsProvider.overrideWithValue(
              _facts(
                isTv: device == DeviceClass.tv,
                isLowOnMemory: isLowOnMemory,
              ),
            ),
          ],
        ),
        platform: platform,
        device: device,
      );
    }

    test('are there on every system but iOS', () async {
      for (final platform in TargetPlatform.values) {
        final scope = await open({}, platform: platform);
        for (final row in rows) {
          expect(
            row.isShown(scope),
            platform != TargetPlatform.iOS,
            reason: '${row.id} on $platform',
          );
        }
      }
    });

    test('say what v2 did when nobody has picked anything', () async {
      final scope = await open({});
      expect(
        [for (final row in rows) row.line(_l10n, scope)],
        [_usual, '3 at a time', 'One connection'],
      );
    });

    test('say that a device low on memory uses only one, beside the number '
        'that was saved', () async {
      const only = 'This device has little memory and uses only one';
      final numbers = [parallelDownloadsRow, downloadConnectionsRow];
      List<String?> lines(ContainerSettingsScope scope) => [
        for (final row in numbers) row.ownLine(_l10n, scope),
      ];
      final phone = await open({'download_chunks': 4}, isLowOnMemory: true);
      expect(lines(phone), ['3 at a time · $only', '4 connections · $only']);
      expect(parallelDownloadsRow.choices(_l10n, phone).chosen, 2);
      // There the number stands at the row's end.
      final tv = await open(
        {'download_chunks': 4},
        device: DeviceClass.tv,
        isLowOnMemory: true,
      );
      expect(lines(tv), [only, only]);
      // One is what it was asked for.
      final one = await open({'download_concurrency': 1}, isLowOnMemory: true);
      expect(lines(one), [null, null]);
      expect(lines(await open({'download_chunks': 4})), [null, null]);
    });

    test("read v2's values: a folder with its path, an empty text as none, and "
        'numbers out of bounds as the engine does', () async {
      final own = await open({
        _key: ' /storage/1A2B-3C4D/Films ',
        'download_concurrency': 0,
        'download_chunks': 99,
      });
      expect(
        [for (final row in rows) row.line(_l10n, own)],
        [
          '\u2066/storage/1A2B-3C4D/Films\u2069',
          'One at a time',
          '8 connections',
        ],
      );
      expect(downloadFolderRow.choices(_l10n, own).chosen, 1);
      final empty = await open({_key: ' '});
      expect(downloadFolderRow.line(_l10n, empty), _usual);
      expect(downloadFolderRow.choices(_l10n, empty).chosen, 0);
    });

    test('offer 1 to 10 downloads and 1 to 8 connections, and store the '
        'numbers as v2 did', () async {
      final scope = await open({});
      final read = scope.container.read;
      expect(
        [for (final one in parallelDownloadsRow.options) one.value],
        [for (var count = 1; count <= 10; count++) count],
      );
      expect(
        [for (final one in downloadConnectionsRow.options) one.value],
        [for (var count = 1; count <= 8; count++) count],
      );
      await parallelDownloadsRow.value.save(read, 10);
      await downloadConnectionsRow.value.save(read, 4);
      expect(prefs.peekRaw('download_concurrency'), 10);
      expect(prefs.peekRaw('download_chunks'), 4);
    });
  });

  group('The folder', () {
    late _Person person;

    Future<void> open(
      WidgetTester tester, {
      Map<String, Object> stored = const {},
      FormFactorPreset preset = FormFactorPreset.phonePortrait,
    }) async {
      person = _Person();
      prefs = await testPreferences(stored);
      await pumpAppScreen(
        tester,
        NfToastHost(
          suppressed: const AlwaysStoppedAnimation<bool>(false),
          child: SettingsPlacePage(
            tree: SettingsTree([
              [
                SettingsSection(
                  id: 'network',
                  title: (_) => 'Network',
                  line: (_, _) => '',
                  icon: downloadFolderRow.icon,
                  page: SettingsPageSpec(
                    id: 'network',
                    title: (_) => 'Network',
                    groups: [SettingsGroup(id: 'downloads', rows: rows)],
                  ),
                ),
              ],
            ]),
            place: SettingsPlace.tryParse('network')!,
            onGo: (_) {},
          ),
        ),
        preset: preset,
        overrides: [
          deviceFactsProvider.overrideWithValue(_facts()),
          preferencesProvider.overrideWithValue(prefs),
          downloadFolderProvider.overrideWithValue(person),
          folderChooserProvider.overrideWithValue(person.choose),
        ],
      );
      await tester.pumpAndSettle();
    }

    /// Opens the choices and takes "Another folder".
    Future<void> another(WidgetTester tester) async {
      await tester.tap(find.text('Download location'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Another folder'));
      await tester.pumpAndSettle(const Duration(milliseconds: 50));
    }

    Finder button(String label) => find.widgetWithText(NfButton, label);

    testWidgets('one that is good at once is kept, and nothing more is shown', (
      tester,
    ) async {
      await open(tester);
      person
        ..choices.add('/card/Films')
        ..says('/card/Films', FolderAnswer.ready);
      await another(tester);
      expect(find.byType(NfButton), findsNothing);
      expect(prefs.peekRaw(_key), '/card/Films');
      expect(find.textContaining('/card/Films'), findsOneWidget);
    });

    testWidgets('one that takes a while is said to be tried, and the form '
        'closes by itself once it is good', (tester) async {
      await open(tester);
      person.choices.add('/slow');
      await another(tester);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.text('Checking whether the app can save there…'),
        findsOneWidget,
      );
      expect(prefs.peekRaw(_key), isNull);
      person.says('/slow', FolderAnswer.ready);
      await tester.pumpAndSettle();
      expect(find.byType(NfButton), findsNothing);
      expect(prefs.peekRaw(_key), '/slow');
    });

    for (final (answer, words) in [
      (FolderAnswer.full, 'There is no room left in that folder.'),
      (
        FolderAnswer.notAllowed,
        "The app isn't allowed to save there. You can change that in your "
            "device's settings.",
      ),
      (
        FolderAnswer.unwritable,
        "The app can't save in that folder. Please choose another one.",
      ),
      (
        FolderAnswer.gone,
        "That folder can't be reached. Is its drive or card still in?",
      ),
    ]) {
      testWidgets('one that is ${answer.name} is refused with a sentence, and '
          'the old one stays until another is good', (tester) async {
        await open(tester, stored: {_key: '/old'});
        person
          ..choices.addAll(['/bad', null, '/good'])
          ..says('/bad', answer)
          ..says('/good', FolderAnswer.ready);
        await another(tester);
        expect(find.text(words), findsOneWidget);
        expect(
          tester.getSemantics(find.text(words)),
          isSemantics(label: words, isLiveRegion: true),
          reason: 'a screen reader says the sentence, and not the form',
        );
        expect(prefs.peekRaw(_key), '/old');
        // Cancel in the system's window: the sentence stays.
        await tester.tap(button('Another folder'));
        await tester.pumpAndSettle();
        expect(find.text(words), findsOneWidget);
        await tester.tap(button('Another folder'));
        await tester.pumpAndSettle();
        expect(find.text(words), findsNothing);
        expect(prefs.peekRaw(_key), '/good');
        expect(person.tried, ['/bad', '/good']);
      });
    }

    testWidgets('Cancel leaves everything as it was: in the window, and in the '
        'form while a folder is tried', (tester) async {
      await open(tester, stored: {_key: '/old'});
      person.choices.addAll([null, '/slow']);
      await another(tester);
      expect(find.byType(NfButton), findsNothing);
      await another(tester);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(button('Cancel'));
      await tester.pumpAndSettle();
      person.says('/slow', FolderAnswer.ready);
      await tester.pumpAndSettle();
      expect(prefs.peekRaw(_key), '/old');
    });

    testLogging('where the system has no window for it, that is said, and the '
        'log has only the kind of the error', (tester) async {
      await open(tester, preset: FormFactorPreset.tv);
      person.choices.add(PlatformException(code: 'none', message: '/secret'));
      await press(tester, 'D');
      expectFocus('settings-network.download-folder');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      await press(tester, 'D');
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(
        find.text('This device has no way to choose a folder.'),
        findsOneWidget,
      );
      expect(button('Another folder'), findsNothing);
      expectLogHoldsNone(['/secret']);
      await press(tester, 'O');
      await tester.pumpAndSettle();
      expect(find.byType(NfButton), findsNothing);
      expect(prefs.peekRaw(_key), isNull);
    });

    testLogging('a folder that Android has no path for is refused, and another '
        'one can be chosen', (tester) async {
      await open(tester);
      person
        ..choices.addAll([
          PlatformException(code: 'unknown_path', message: '/secret'),
          '/card/Films',
        ])
        ..says('/card/Films', FolderAnswer.ready);
      await another(tester);
      expect(
        find.text(
          "The app can't save in that folder. Please choose another "
          'one.',
        ),
        findsOneWidget,
      );
      expectLogHoldsNone(['/secret']);
      await tester.tap(button('Another folder'));
      await tester.pumpAndSettle();
      expect(prefs.peekRaw(_key), '/card/Films');
    });

    testWidgets('a second press while the window stands there says '
        'nothing', (tester) async {
      await open(tester);
      person.choices.add(PlatformException(code: 'already_active'));
      await another(tester);
      expect(find.byType(NfButton), findsNothing);
      expect(prefs.peekRaw(_key), isNull);
    });

    testWidgets("the first choice goes back to the device's own", (
      tester,
    ) async {
      await open(tester, stored: {_key: '/old'});
      await tester.tap(find.text('Download location'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_usual));
      await tester.pumpAndSettle();
      expect(prefs.peekRaw(_key), isNull);
      expect(find.text(_usual), findsOneWidget);
      expect(person.tried, isEmpty);
    });
  });
}
