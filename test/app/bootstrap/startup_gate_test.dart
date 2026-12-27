// Task 1G-12: StartupGate, which shows the app, or the screen that the start-up
// phase calls for, and the one toast of a safe start.
//
// The gate reads the phase from appStartupProvider, so the tests give it an
// AppStartup whose phase they set: the real one builds it from the preferences
// and 1G-13 gives it its work. The gate sits where the app puts it, above the
// navigator and inside the toast host, which pumpNf's `around` stands in for.
import 'dart:async' show unawaited;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show LogicalKeyboardKey, SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show ProviderContainer, ProviderScope;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart'
    show GoRoute, GoRouter, StatefulShellBranch, StatefulShellRoute;
import 'package:path/path.dart' as p;
import 'package:nightfall/nightfall.dart'
    show
        NfButton,
        NfTheme,
        NfToastController,
        NfToastHost,
        NfToastKind,
        NfToasts,
        showNfDialog;
import 'package:sky_core/sky_core.dart' show DeviceFacts, SafeStartDecision;
import 'package:sky_data/sky_data.dart'
    show ImportProgress, ImportStep, Profile, V2ImportTrouble;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, press, pumpNf, pumpNfRouter;
import 'package:skystream/app/app.dart';
import 'package:skystream/app/background/idle_signals.dart'
    show IdleActivityScope;
import 'package:skystream/app/bootstrap/app_startup.dart';
import 'package:skystream/app/bootstrap/import_mark.dart';
import 'package:skystream/app/bootstrap/migration_screen.dart';
import 'package:skystream/app/bootstrap/startup_gate.dart';
import 'package:skystream/app/bootstrap/startup_phase.dart';
import 'package:skystream/app/bootstrap/still_view.dart';
import 'package:skystream/app/router/app_router.dart' show appRouterProvider;
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/shell/back_shortcuts.dart' show BackShortcuts;
import 'package:skystream/common/data/data_providers.dart';
import 'package:skystream/app/storage/app_reset.dart'
    show AppReset, ResetOutcome, appResetProvider;
import 'package:skystream/app/storage/factory_reset.dart'
    show FactoryReset, factoryResetProvider;
import 'package:skystream/common/diagnostics/diagnostics_providers.dart';
import 'package:skystream/common/profiles/profiles.dart'
    show ProfileAsked, whoIsWatchingPageProvider;
import 'package:skystream/features/profiles/profiles.dart' show WhoIsWatching;
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../support/app_test_overrides.dart';
import '../support/test_preferences.dart';

final _l10n = AppLocalizationsEn();

/// A Factory Reset that only its question is shown of: anything asked of it
/// fails the test.
final class _UnaskedReset implements FactoryReset {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final _step3 = ImportProgress(
  step: ImportStep.history,
  stepIndex: 2,
  stepCount: ImportStep.values.length,
  done: 3,
  total: 10,
);

final _step4 = ImportProgress(
  step: ImportStep.library,
  stepIndex: 3,
  stepCount: ImportStep.values.length,
  done: 0,
  total: 0,
);

const _notice = 'SkyStream started without extensions after two failed starts.';

/// An import that failed at the history: the kind that offers Skip this part.
final _historyFailed = StartupMigrationFailed(
  StateError('x'),
  step: ImportStep.history,
);

const _historyFailedTitle = "Couldn't bring over your watch history.";

/// A start-up that is in the phase the test says, and records the calls it
/// gets in [_calls].
class FakeStartup extends AppStartup {
  FakeStartup(this._initial, this._calls);

  final StartupPhase _initial;
  final List<String> _calls;

  @override
  StartupPhase build() => _initial;

  /// What start-up does as it goes: the phase changes.
  void emit(StartupPhase phase) => state = phase;

  @override
  Future<void> start() async => _calls.add('start');

  @override
  Future<void> retryMigration() async => _calls.add('retryMigration');

  @override
  Future<void> skipMigration() async => _calls.add('skipMigration');

  @override
  void postponeMigration() => _calls.add('postponeMigration');

  @override
  Future<void> retryStorage() async => _calls.add('retryStorage');
}

/// Pumps `StartupGate(child: app)`, whose app is `Text('app')` unless given, as
/// the app would, on a phone unless [preset] says otherwise: inside the toast
/// host, and below a root scope that holds the fake start-up and the safe-start
/// [decision]. The overrides are a variable, as a root scope's must be (1E
/// Ruling 35).
Future<FakeStartup> host(
  WidgetTester tester, {
  StartupPhase phase = const StartupReady(),
  SafeStartDecision decision = SafeStartDecision.normal,
  List<String>? calls,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Widget app = const Text('app'),
  AppReset? reset,
  List<Override> more = const [],
}) async {
  final startup = FakeStartup(phase, calls ?? <String>[]);
  final overrides = <Override>[
    appStartupProvider.overrideWith(() => startup),
    safeStartDecisionProvider.overrideWithValue(decision),
    if (reset != null) appResetProvider.overrideWithValue(reset),
    ...more,
  ];
  final suppressed = ValueNotifier<bool>(false);
  addTearDown(suppressed.dispose);
  await pumpNf(
    tester,
    StartupGate(child: app),
    preset: preset,
    theme: NfTheme.build(device: preset.device),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    around: (navigator) =>
        NfToastHost(suppressed: suppressed, child: navigator),
    above: (app) => ProviderScope(overrides: overrides, child: app),
  );
  return startup;
}

/// Lets the migration screen reveal itself, and a toast come in.
Future<void> settle(WidgetTester tester) async {
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}

const _tvFacts = DeviceFacts(
  isTv: true,
  isDesktopOs: false,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 2048,
);

const _desktopFacts = DeviceFacts(
  isTv: false,
  isDesktopOs: true,
  osLowRamFlag: false,
  is32BitUserland: false,
  totalRamMb: 8192,
);

const _skipExtensions = SafeStartDecision(
  skipExtensions: true,
  failedStarts: 2,
);

void main() {
  group('StartupGate', () {
    testWidgets(
      'each phase shows its screen: ready the app, migrating and stalled the migration screen, a storage failure Retry, a newer data file its message',
      (tester) async {
        final startup = await host(tester);
        expect(find.text('app'), findsOneWidget);
        expect(find.byType(MigrationScreen), findsNothing);
        expect(find.byType(StartupFailureView), findsNothing);

        startup.emit(const StartupMigrating(null));
        await settle(tester);
        expect(find.text('app'), findsNothing);
        final running = tester.widget<MigrationScreen>(
          find.byType(MigrationScreen),
        );
        expect(
          [running.progress, running.error, running.stalled],
          [null, null, false],
        );
        expect(find.text('Updating your library'), findsOneWidget);

        startup.emit(const StartupMigrationStalled());
        await settle(tester);
        expect(find.text('app'), findsNothing);
        final stalled = tester.widget<MigrationScreen>(
          find.byType(MigrationScreen),
        );
        expect([stalled.stalled, stalled.error], [true, null]);
        expect(stalled.onRetry, isNotNull);
        expect(stalled.onSkip, isNotNull);
        expect(
          find.text("Updating your library didn't finish the last two times."),
          findsOneWidget,
        );

        final failure = StateError('the import failed');
        startup.emit(StartupMigrationFailed(failure, step: ImportStep.history));
        await settle(tester);
        final failed = tester.widget<MigrationScreen>(
          find.byType(MigrationScreen),
        );
        expect(failed.error, same(failure));
        expect(failed.stalled, isFalse);
        expect(failed.onRetry, isNotNull);
        expect(failed.onSkip, isNotNull);
        expect(find.text(_historyFailedTitle), findsOneWidget);

        final storage = StateError('the database would not open');
        startup.emit(StartupStorageFailed(storage));
        await settle(tester);
        expect(find.byType(MigrationScreen), findsNothing);
        final view = tester.widget<StartupFailureView>(
          find.byType(StartupFailureView),
        );
        expect(view.error, same(storage));
        expect(view.newerVersion, isFalse);
        expect(view.onRetry, isNotNull);
        expect(find.text(_l10n.startupError), findsOneWidget);
        expect(find.text('Retry'), findsOneWidget);

        // A full device is no reason to offer that all goes.
        startup.emit(StartupStorageFailed(storage, noRoom: true));
        await settle(tester);
        expect(
          find.text("There's no room left on this device."),
          findsOneWidget,
        );
        expect(find.text('Try again'), findsOneWidget);
        expect(find.text(_l10n.factoryReset), findsNothing);

        final newer = StateError('written by schema 9');
        startup.emit(StartupStorageNewerVersion(newer));
        await settle(tester);
        final newerView = tester.widget<StartupFailureView>(
          find.byType(StartupFailureView),
        );
        expect(newerView.error, same(newer));
        expect(newerView.newerVersion, isTrue);
        expect(
          find.text('This library is from a newer version of SkyStream'),
          findsOneWidget,
        );
        expect(find.text(_l10n.startupError), findsNothing);
        expect(find.text('Retry'), findsNothing);

        startup.emit(const StartupReady());
        await settle(tester);
        expect(find.text('app'), findsOneWidget);
        expect(find.byType(StartupFailureView), findsNothing);
      },
    );

    testWidgets(
      'after a safe start the notice toast shows once, when the app is ready',
      (tester) async {
        final startup = await host(
          tester,
          phase: const StartupMigrating(null),
          decision: _skipExtensions,
        );
        await settle(tester);
        expect(find.text(_notice), findsNothing, reason: 'not while it runs');

        startup.emit(const StartupReady());
        await settle(tester);
        expect(find.text('app'), findsOneWidget);
        expect(find.text(_notice), findsOneWidget);

        // Two rebuilds, with the toast up: still the one.
        tester.element(find.byType(StartupGate)).markNeedsBuild();
        await tester.pump();
        tester.element(find.byType(StartupGate)).markNeedsBuild();
        await tester.pump();
        expect(find.text(_notice), findsOneWidget);

        // Gone after its time, and never shown again: not by a rebuild, and not
        // by the app coming back from a storage failure.
        await tester.pump(const Duration(seconds: 5));
        await settle(tester);
        expect(find.text(_notice), findsNothing);
        tester.element(find.byType(StartupGate)).markNeedsBuild();
        await settle(tester);
        startup.emit(StartupStorageFailed(StateError('x')));
        await settle(tester);
        startup.emit(const StartupReady());
        await settle(tester);
        expect(find.text('app'), findsOneWidget);
        expect(find.text(_notice), findsNothing);
      },
    );

    testWidgets(
      'a start that was ready from the first frame shows the notice too',
      (tester) async {
        await host(tester, decision: _skipExtensions);
        await settle(tester);
        expect(find.text('app'), findsOneWidget);
        expect(find.text(_notice), findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
      },
    );

    testWidgets(
      'who is there: the empty ground until there is a question, then '
      'its page, and Back closes what stands above that',
      (tester) async {
        final maya = Profile(id: '1' * 32, position: 1, name: 'Maya');
        late BuildContext page;
        final startup = await host(
          tester,
          phase: const StartupAsksWho(),
          more: [
            whoIsWatchingPageProvider.overrideWithValue(
              (profiles, last) => Builder(
                builder: (context) {
                  page = context;
                  return Text('${profiles.length}, ${last.name}');
                },
              ),
            ),
          ],
        );
        expect(find.byType(StillView), findsOneWidget);
        expect(find.text('app'), findsNothing);

        startup.emit(
          StartupAsksWho(
            ProfileAsked([
              const Profile(id: Profile.firstId, position: 0),
              maya,
            ], maya),
          ),
        );
        await tester.pump();
        expect(find.byType(StillView), findsNothing);
        expect(find.text('2, Maya'), findsOneWidget);
        unawaited(
          showNfDialog<void>(page, builder: (_) => const Text('Forgot PIN?')),
        );
        await settle(tester);
        expect(find.text('Forgot PIN?'), findsOneWidget);
        expect(await tester.binding.handlePopRoute(), isTrue);
        await settle(tester);
        expect(find.text('Forgot PIN?'), findsNothing);
        expect(find.text('2, Maya'), findsOneWidget);

        startup.emit(const StartupReady());
        await tester.pump();
        expect(find.text('app'), findsOneWidget);
      },
    );

    testWidgets('the page of the question has the letters of the app, though '
        'none of its pages is around it', (tester) async {
      const first = Profile(id: Profile.firstId, position: 0);
      await host(
        tester,
        phase: const StartupAsksWho(ProfileAsked([first], first)),
        more: [
          whoIsWatchingPageProvider.overrideWithValue(
            (profiles, last) => WhoIsWatching(profiles: profiles, last: last),
          ),
        ],
      );
      await settle(tester);
      final question = tester.widget<RichText>(
        find.descendant(
          of: find.text("Who's watching?"),
          matching: find.byType(RichText),
        ),
      );
      expect(question.text.style!.decoration, isNot(TextDecoration.underline));
    });

    testWidgets('a normal start shows no notice', (tester) async {
      final startup = await host(tester, phase: const StartupMigrating(null));
      await settle(tester);
      startup.emit(const StartupReady());
      await settle(tester);
      expect(find.text('app'), findsOneWidget);
      expect(find.text(_notice), findsNothing);
    });

    testWidgets('the notice is one info toast, from the app\'s own strings', (
      tester,
    ) async {
      await host(tester, decision: _skipExtensions);
      await settle(tester);
      final toast = (NfToasts.of(
        tester.element(find.byType(StartupGate)),
      ) as NfToastController).current;
      expect(toast, isNotNull);
      expect(toast!.kind, NfToastKind.info);
      expect(toast.message, _notice);
      // The message is the string of the key, in the language of the app.
      expect(
        AppLocalizations.of(tester.element(find.byType(StartupGate)))!
            .safeStartNotice,
        toast.message,
      );
      await tester.pump(const Duration(seconds: 5));
    });

    for (final (outcome, title, says, kind, seconds) in [
      (
        ResetOutcome.done,
        null,
        'Settings, bookmarks and history are cleared.',
        NfToastKind.success,
        3,
      ),
      (
        ResetOutcome.refused,
        "Couldn't reset. Nothing was changed.",
        'It may need some free space.',
        NfToastKind.error,
        8,
      ),
      (
        ResetOutcome.partly,
        'Not everything could be cleared.',
        'Restart SkyStream and try again. It may need some free space.',
        NfToastKind.error,
        8,
      ),
    ]) {
      testWidgets('after a reset that is ${outcome.name} it says so once, and '
          'no more of the safe start', (tester) async {
        final reset = AppReset(clearData: (_) async {})..leave(outcome);
        final startup = await host(
          tester,
          decision: _skipExtensions,
          reset: reset,
        );
        await settle(tester);
        final toasts = NfToasts.of(
          tester.element(find.byType(StartupGate)),
        ) as NfToastController;
        final toast = toasts.current!;
        expect([toast.title, toast.message, toast.kind], [title, says, kind]);
        await tester.pump(Duration(seconds: seconds - 1, milliseconds: 500));
        await settle(tester);
        expect(toasts.current, isNull);
        startup.emit(StartupStorageFailed(StateError('x')));
        await settle(tester);
        startup.emit(const StartupReady());
        await settle(tester);
        expect(toasts.current, isNull);
      });
    }

    group('on a TV', () {
      /// What the shell is to focus: a stop that has it. It must be enabled: a
      /// disabled button takes no focus.
      final shell = NfButton(
        label: 'app',
        onPressed: () {},
        stopId: 'shell-stop',
        autofocus: true,
      );

      testWidgets(
        'a storage failure after the app is up gives Retry the focus',
        (tester) async {
          // The shell is up and has focus when the data layer fails: its focused
          // node is still in the tree as the failure screen is built.
          final startup = await host(
            tester,
            preset: FormFactorPreset.tv,
            app: shell,
          );
          await tester.pump();
          expectFocus('shell-stop');
          startup.emit(StartupStorageFailed(StateError('x')));
          await settle(tester);
          expect(find.byType(StartupFailureView), findsOneWidget);
          expectFocus('startup-retry');
        },
      );

      testWidgets(
        'an import that fails gives Retry the focus, and the app that follows its own',
        (tester) async {
          final startup = await host(
            tester,
            phase: const StartupMigrating(null),
            preset: FormFactorPreset.tv,
            app: shell,
          );
          await settle(tester);
          startup.emit(_historyFailed);
          await settle(tester);
          expectFocus('migration-retry');
          startup.emit(const StartupReady());
          await settle(tester);
          expectFocus('shell-stop');
        },
      );
    });

    group('what its screens call', () {
      // Plan 7A, Task 2: every case of its table, with the buttons in their
      // order. Not now is postponeMigration.
      const tryAgain = ('Try again', 'retryMigration');
      const skipPart = ('Skip this part', 'skipMigration');
      const skipRest = ('Skip the rest', 'skipMigration');
      const notNow = ('Not now', 'postponeMigration');
      const stalled = "Updating your library didn't finish the last two times.";
      const noRoom = "There's no room left on this device.";
      final error = StateError('x');
      for (final (name, phase, title, buttons)
          in <(String, StartupPhase, String, List<(String, String)>)>[
            (
              'a step failed',
              _historyFailed,
              _historyFailedTitle,
              [tryAgain, skipPart],
            ),
            (
              'a step failed for another reason than room',
              StartupMigrationFailed(
                error,
                step: ImportStep.history,
                reason: V2ImportTrouble.other,
              ),
              _historyFailedTitle,
              [tryAgain, skipPart],
            ),
            (
              'stalled',
              const StartupMigrationStalled(),
              stalled,
              [tryAgain, skipPart],
            ),
            (
              'stalled at a part',
              const StartupMigrationStalled(step: ImportStep.history),
              stalled,
              [tryAgain, skipPart],
            ),
            (
              'stalled again after a skip',
              const StartupMigrationStalled(
                step: ImportStep.history,
                again: true,
              ),
              stalled,
              [tryAgain, skipRest],
            ),
            (
              'a step without room',
              StartupMigrationFailed(
                error,
                step: ImportStep.history,
                reason: V2ImportTrouble.noRoom,
              ),
              noRoom,
              [tryAgain, notNow],
            ),
            (
              'no room for the database',
              StartupMigrationFailed(error, reason: V2ImportTrouble.noRoom),
              noRoom,
              [tryAgain],
            ),
            (
              'outside a step',
              StartupMigrationFailed(
                error,
                reason: V2ImportTrouble.outsideSteps,
              ),
              "Updating your library didn't finish.",
              [tryAgain, notNow],
            ),
            (
              'an error that is not the importer\'s',
              StartupMigrationFailed(error),
              "Updating your library didn't finish.",
              [tryAgain, notNow],
            ),
          ]) {
        testWidgets('$name: ${[for (final (label, _) in buttons) label]}', (
          tester,
        ) async {
          final calls = <String>[];
          await host(tester, phase: phase, calls: calls);
          await settle(tester);
          expect(find.text(title), findsOneWidget);
          expect(
            [
              for (final button in tester.widgetList<NfButton>(
                find.byType(NfButton),
              ))
                button.label,
            ],
            [for (final (label, _) in buttons) label],
          );
          for (final (label, _) in buttons) {
            await tester.tap(find.widgetWithText(NfButton, label));
          }
          expect(calls, [for (final (_, call) in buttons) call]);
        });
      }

      test('a phase that waits for nobody offers nothing', () {
        for (final phase in [
          const StartupReady(),
          const StartupMigrating(null),
          StartupStorageFailed(error),
          StartupStorageNewerVersion(error),
        ]) {
          expect(migrationChoicesOf(phase), isEmpty);
        }
      });

      testWidgets('a storage failure: Retry is retryStorage', (tester) async {
        final calls = <String>[];
        await host(
          tester,
          phase: StartupStorageFailed(StateError('x')),
          calls: calls,
        );
        await tester.pump();
        await tester.tap(find.widgetWithText(NfButton, 'Retry'));
        expect(calls, ['retryStorage']);
      });

      testWidgets('a newer data file: no Retry, and nothing at the press of a '
          'key', (tester) async {
        final calls = <String>[];
        await host(
          tester,
          phase: StartupStorageNewerVersion(StateError('x')),
          calls: calls,
        );
        await tester.pump();
        // The way out that is left deletes the library, so it asks first
        // (factory_reset_dialog_test.dart).
        expect(find.byType(NfButton), findsOneWidget);
        expect(
          find.widgetWithText(NfButton, _l10n.factoryReset),
          findsOneWidget,
        );
        expect(calls, isEmpty);
      });
    });

    testWidgets('progress follows the notifier, step by step', (tester) async {
      final startup = await host(tester, phase: StartupMigrating(_step3));
      await settle(tester);
      expect(
        find.text('Step 3 of ${ImportStep.values.length}'),
        findsOneWidget,
      );

      startup.emit(StartupMigrating(_step4));
      await tester.pump();
      expect(find.text('Step 3 of ${ImportStep.values.length}'), findsNothing);
      expect(
        find.text('Step 4 of ${ImportStep.values.length}'),
        findsOneWidget,
      );
    });

    testWidgets(
      'a failure that comes before the screen shows, shows it once the delay is up',
      (tester) async {
        final startup = await host(tester, phase: const StartupMigrating(null));
        await tester.pump(const Duration(milliseconds: 100));
        startup.emit(_historyFailed);
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text(_historyFailedTitle), findsNothing);
        await tester.pump(const Duration(milliseconds: 150));
        expect(find.text(_historyFailedTitle), findsOneWidget);
      },
    );

    testWidgets('an import that ends before the screen shows never shows it', (
      tester,
    ) async {
      // A fresh install: nothing to import, and the app takes the screen's
      // place within milliseconds.
      final startup = await host(tester, phase: const StartupMigrating(null));
      await tester.pump(const Duration(milliseconds: 100));
      startup.emit(const StartupReady());
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Updating your library'), findsNothing);
      expect(find.text('app'), findsOneWidget);
    });
  });

  group('AppStartup, the shell', () {
    /// The first phase for preferences that hold [stored], read before the
    /// first frame.
    /// A support folder, with the mark of a run in it that was [cutOff].
    Directory supportFolder({required bool cutOff}) {
      final support = Directory.systemTemp.createTempSync('startup_gate_test_');
      addTearDown(() => support.deleteSync(recursive: true));
      if (cutOff) {
        File(p.join(support.path, ImportMark.fileName)).createSync();
      }
      return support;
    }

    Future<StartupPhase> firstPhase(
      Map<String, Object> stored, {
      bool cutOff = false,
    }) async {
      final prefs = await testPreferences(stored);
      final container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          appSupportDirectoryProvider.overrideWithValue(
            supportFolder(cutOff: cutOff),
          ),
        ],
      );
      addTearDown(container.dispose);
      return container.read(appStartupProvider);
    }

    test(
      'a done import starts ready, whatever the count of interrupted launches',
      () async {
        expect(await firstPhase({'v2_import_version': 1}), isA<StartupReady>());
        expect(
          await firstPhase({
            'v2_import_version': 1,
            'v2_import_interrupted_launches': 5,
          }),
          isA<StartupReady>(),
          reason: 'a done import is done',
        );
        expect(
          await firstPhase({'v2_import_version': 2}),
          isA<StartupReady>(),
          reason: 'from the importer\'s version, and past it',
        );
      },
    );

    test(
      'an import that has not run starts migrating, with no progress yet',
      () async {
        for (final stored in <Map<String, Object>>[
          {},
          {'v2_import_version': 0},
          {'v2_import_interrupted_launches': 1},
        ]) {
          final phase = await firstPhase(stored, cutOff: true);
          expect(phase, isA<StartupMigrating>(), reason: '$stored');
          expect(
            (phase as StartupMigrating).progress,
            isNull,
            reason: '$stored',
          );
        }
      },
    );

    test(
      'two launches that began the import and did not finish it start stalled',
      () async {
        expect(
          await firstPhase({'v2_import_interrupted_launches': 2}, cutOff: true),
          isA<StartupMigrationStalled>(),
        );
        expect(
          await firstPhase({'v2_import_interrupted_launches': 3}, cutOff: true),
          isA<StartupMigrationStalled>(),
        );
      },
    );

    // The review of 7A's Task 2, second look: a full device can't save the 0.
    test(
      'a run that ended by itself is no cut-off one, whatever the count that '
      'could not be put back says',
      () async {
        expect(
          await firstPhase({'v2_import_interrupted_launches': 2}),
          isA<StartupMigrating>(),
        );
      },
    );

    test('it reads the preferences and builds neither the importer nor the database', () async {
      // Both are overridden to throw: building either, as peekDone() on the
      // importer would, fails the read. The first frame must not open a database.
      final prefs = await testPreferences({
        'v2_import_interrupted_launches': 2,
      });
      final container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(prefs),
          appSupportDirectoryProvider.overrideWithValue(
            supportFolder(cutOff: true),
          ),
        ],
      );
      addTearDown(container.dispose);
      expect(
        container.read(appStartupProvider),
        isA<StartupMigrationStalled>(),
      );
      expect(container.read(v2ImporterProvider.exists), isFalse);
      expect(container.read(appDatabaseProvider.exists), isFalse);
    });
  });

  group('SkyStreamApp', () {
    /// Pumps the app on the harness's overrides and a start-up in [phase].
    Future<FakeStartup> pumpAppAt(
      WidgetTester tester,
      StartupPhase phase,
      List<String> calls, {
      DeviceFacts? facts,
    }) async {
      final startup = FakeStartup(phase, calls);
      final overrides = <Override>[
        ...await appTestOverrides(facts: facts),
        appStartupProvider.overrideWith(() => startup),
        factoryResetProvider.overrideWithValue(_UnaskedReset()),
      ];
      await tester.pumpWidget(
        ProviderScope(overrides: overrides, child: const SkyStreamApp()),
      );
      await tester.pump(const Duration(milliseconds: 500));
      return startup;
    }

    testWidgets(
      'puts the gate in front of the router: the screen takes the page\'s place until the import is done',
      (tester) async {
        final startup = await pumpAppAt(
          tester,
          const StartupMigrating(null),
          <String>[],
        );
        expect(find.byType(MigrationScreen), findsOneWidget);
        expect(find.byType(ListView), findsNothing, reason: 'no page yet');
        expect(find.byType(Navigator), findsNothing);

        startup.emit(const StartupReady());
        await tester.pumpAndSettle();
        expect(find.byType(MigrationScreen), findsNothing);
        expect(
          find.byType(ListView),
          findsOneWidget,
          reason: 'the router\'s page',
        );
      },
    );

    testWidgets(
      'the gate is the last link: inside the idle-activity scope, around the router',
      (tester) async {
        await pumpAppAt(tester, const StartupReady(), <String>[]);
        expect(
          find.descendant(
            of: find.byType(IdleActivityScope),
            matching: find.byType(StartupGate),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byType(StartupGate),
            matching: find.byType(Navigator),
          ),
          findsWidgets,
        );
      },
    );

    testWidgets('a start that is ready shows the page at once', (tester) async {
      await pumpAppAt(tester, const StartupReady(), <String>[]);
      expect(find.byType(MigrationScreen), findsNothing);
      expect(find.byType(ListView), findsOneWidget);
    });

    testWidgets('starts the start-up work once, as the app is built', (
      tester,
    ) async {
      final calls = <String>[];
      await pumpAppAt(tester, const StartupReady(), calls);
      expect(calls, ['start']);

      tester.element(find.byType(SkyStreamApp)).markNeedsBuild();
      await tester.pump();
      expect(calls, ['start'], reason: 'a rebuild does not start it again');
    });

    testWidgets(
      'on a TV the remote starts on Retry in the real chain, above the navigator, and reaches Skip this part',
      (tester) async {
        // Through the app's own root, where no route is above the stops: the
        // screens' tests host them as the home of a route.
        final calls = <String>[];
        await pumpAppAt(tester, _historyFailed, calls, facts: _tvFacts);
        expectFocus('migration-retry');
        await press(tester, 'R');
        expectFocus('migration-skip');
        await press(tester, 'O');
        expect(calls, ['start', 'skipMigration']);
      },
    );

    // The focus was on Skip this part when it was pressed. If the next failure
    // started there, a second press of OK would skip that part too.
    for (final (name, runs) in [
      ('while the import runs on', true),
      ('within one frame', false),
    ]) {
      testWidgets(
        'on a TV a failure that follows a skip $name starts on Try again, whatever its buttons are',
        (tester) async {
          final calls = <String>[];
          await pumpAppAt(tester, _historyFailed, calls, facts: _tvFacts);
          final startup = ProviderScope.containerOf(
            tester.element(find.byType(StartupGate)),
          ).read(appStartupProvider.notifier) as FakeStartup;
          for (final (phase, second) in [
            (
              StartupMigrationFailed(StateError('y'), step: ImportStep.library),
              'migration-skip',
            ),
            (
              StartupMigrationFailed(
                StateError('z'),
                step: ImportStep.downloads,
                reason: V2ImportTrouble.noRoom,
              ),
              'migration-later',
            ),
          ]) {
            await press(tester, 'R');
            expectFocus('migration-skip');
            await press(tester, 'O');
            if (runs) {
              startup.emit(StartupMigrating(_step4));
              await settle(tester);
              expect(find.byType(NfButton), findsNothing);
            }
            startup.emit(phase);
            await tester.pump();
            await tester.pump();
            expectFocus('migration-retry');
            await press(tester, 'R');
            expectFocus(second);
            if (second == 'migration-skip') await press(tester, 'L');
          }
        },
      );
    }

    testWidgets('a storage failure on a TV starts on Retry, and OK retries', (
      tester,
    ) async {
      final calls = <String>[];
      await pumpAppAt(
        tester,
        StartupStorageFailed(StateError('x')),
        calls,
        facts: _tvFacts,
      );
      expectFocus('startup-retry');
      await press(tester, 'O');
      expect(calls, ['start', 'retryStorage']);
    });

    // The gate takes the router out of the tree, and with it the navigator's
    // own autofocused focus scope. With nothing under the app's shortcuts
    // focused, Tab and Enter went nowhere on a desktop, and a click on a button
    // did not give it focus either (1G-12's review).
    for (final (name, phase) in <(String, StartupPhase)>[
      ('a failed import', _historyFailed),
      ('a stalled import', const StartupMigrationStalled()),
    ]) {
      testWidgets(
        'on a desktop with a keyboard, Tab goes to Retry and then to Skip this part, and Enter presses it ($name)',
        (tester) async {
          final calls = <String>[];
          await pumpAppAt(tester, phase, calls, facts: _desktopFacts);
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          expectFocus('migration-retry');
          await tester.sendKeyEvent(LogicalKeyboardKey.tab);
          await tester.pump();
          expectFocus('migration-skip');
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pump();
          expect(calls, ['start', 'skipMigration']);
        },
      );
    }

    testWidgets(
      'on a desktop with a keyboard, Enter on the first Tab presses Retry, and Shift+Tab comes back to it',
      (tester) async {
        final calls = <String>[];
        await pumpAppAt(tester, _historyFailed, calls, facts: _desktopFacts);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
        expect(calls, ['start', 'retryMigration']);

        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        expectFocus('migration-skip');
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pump();
        expectFocus('migration-retry');
      },
    );

    testWidgets('a storage failure on a desktop: Enter presses Retry', (
      tester,
    ) async {
      // Its Retry has autofocus, so a key reaches it without a Tab first.
      final calls = <String>[];
      await pumpAppAt(
        tester,
        StartupStorageFailed(StateError('x')),
        calls,
        facts: _desktopFacts,
      );
      expectFocus('startup-retry');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(calls, ['start', 'retryStorage']);
    });

    group('Back', () {
      /// The names of the platform calls the app makes, from [tester].
      List<String> recordPlatformCalls(WidgetTester tester) {
        final calls = <String>[];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            calls.add(call.method);
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        return calls;
      }

      for (final (name, phase) in <(String, StartupPhase)>[
        (
          'a library from a newer version',
          StartupStorageNewerVersion(StateError('x')),
        ),
        ('a storage failure', StartupStorageFailed(StateError('x'))),
        ('a failed import', _historyFailed),
      ]) {
        testWidgets('on $name the remote\'s Back leaves the app', (
          tester,
        ) async {
          // Nothing is pushed above the screen and no navigator is mounted below
          // it, so the system's Back is the app's exit (1G Ruling 24).
          final platform = recordPlatformCalls(tester);
          await pumpAppAt(tester, phase, <String>[], facts: _tvFacts);
          expect(platform, isNot(contains('SystemNavigator.pop')));
          await press(tester, 'B');
          expect(platform, contains('SystemNavigator.pop'));
        });
      }

      testWidgets('Factory Reset asks above a storage failure and a newer '
          'library: Back closes the question first, and leaves the app after '
          'that', (tester) async {
        for (final phase in <StartupPhase>[
          StartupStorageFailed(StateError('x')),
          StartupStorageNewerVersion(StateError('x')),
        ]) {
          final platform = recordPlatformCalls(tester);
          await pumpAppAt(tester, phase, <String>[], facts: _tvFacts);
          await press(
            tester,
            phase is StartupStorageNewerVersion ? 'DO' : 'RO',
          );
          await tester.pumpAndSettle();
          expect(find.text(_l10n.factoryResetDialogTitle), findsOneWidget);
          await press(tester, 'B');
          await tester.pumpAndSettle();
          expect(find.text(_l10n.factoryResetDialogTitle), findsNothing);
          expect(find.byType(StartupFailureView), findsOneWidget);
          expectFocus('startup-factory');
          expect(platform, isNot(contains('SystemNavigator.pop')));
          await press(tester, 'B');
          expect(platform, contains('SystemNavigator.pop'));
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('on a desktop Esc closes the question of Factory Reset', (
        tester,
      ) async {
        await pumpAppAt(
          tester,
          StartupStorageFailed(StateError('x')),
          <String>[],
          facts: _desktopFacts,
        );
        await tester.tap(find.widgetWithText(NfButton, _l10n.factoryReset));
        await tester.pumpAndSettle();
        expect(find.text(_l10n.factoryResetDialogTitle), findsOneWidget);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.text(_l10n.factoryResetDialogTitle), findsNothing);
        expect(find.byType(StartupFailureView), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('Esc on a start-up screen goes nowhere, and is no error', (
        tester,
      ) async {
        // BackShortcuts, above the gate, pops through the router. This phase
        // was shown from the first frame, so the router was never mounted and
        // has nothing to pop: a keyboard's Back never leaves the app.
        final platform = recordPlatformCalls(tester);
        await pumpAppAt(tester, _historyFailed, <String>[], facts: _tvFacts);
        expectFocus('migration-retry');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(platform, isNot(contains('SystemNavigator.pop')));
        expect(find.byType(MigrationScreen), findsOneWidget);
        expectFocus('migration-retry');
      });

      for (final (name, phase) in <(String, StartupPhase)>[
        ('a running import', StartupMigrating(_step3)),
        ('a failed import', _historyFailed),
        (
          'a library from a newer version',
          StartupStorageNewerVersion(StateError('x')),
        ),
      ]) {
        testWidgets(
          'on a desktop, Esc and Tab on $name go nowhere, and are no error',
          (tester) async {
            // The screen's focus scope gives its keys a home, so Esc now
            // reaches BackShortcuts on a desktop, where nothing had focus
            // before. It pops through the router. For a phase shown from the
            // first frame, as these are, the router was never mounted, so it
            // has no match and nothing to pop. After a ready start whose
            // database then fails, it was mounted and has been taken out: the
            // group below.
            final platform = recordPlatformCalls(tester);
            await pumpAppAt(tester, phase, <String>[], facts: _desktopFacts);
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await tester.pump();
            await tester.sendKeyEvent(LogicalKeyboardKey.tab);
            await tester.pump();
            await tester.sendKeyEvent(LogicalKeyboardKey.escape);
            await tester.pump();
            expect(tester.takeException(), isNull);
            expect(platform, isNot(contains('SystemNavigator.pop')));
            expect(
              find.byType(
                phase is StartupStorageFailed
                    ? StartupFailureView
                    : MigrationScreen,
              ),
              findsOneWidget,
            );
          },
        );
      }
    });
  });

  // 1G-12's re-review. After a ready start whose database then fails, the router
  // was mounted and the gate has taken it out of the tree. The router still
  // holds its location, whose last match is the shell route's, and that match's
  // navigator has no state. The focus scope of the failure screen gives a key a
  // home, so Esc and Alt+Left reach 1E's BackShortcuts, whose dispatcher popped
  // that router and threw a null check from go_router.
  group('the Back of a keyboard, after the router was mounted and taken out', () {
    /// A ready start, over a router with a shell route as the app's route table
    /// has, in the app's own pieces on the way of a keyboard's Back: the focus
    /// engine, `BackShortcuts` and the gate, round the router.
    Future<FakeStartup> pumpReadyShell(WidgetTester tester) async {
      final startup = FakeStartup(const StartupReady(), <String>[]);
      final overrides = <Override>[
        appStartupProvider.overrideWith(() => startup),
        safeStartDecisionProvider.overrideWithValue(SafeStartDecision.normal),
        appRouterProvider.overrideWith((ref) {
          final router = GoRouter(
            routes: [
              StatefulShellRoute.indexedStack(
                builder: (context, state, shell) => shell,
                branches: [
                  StatefulShellBranch(
                    routes: [
                      GoRoute(
                        path: '/',
                        builder: (context, state) => const Text('the shell'),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          );
          ref.onDispose(router.dispose);
          return router;
        }),
        playerOnTopProvider.overrideWith((ref) {
          final onTop = ValueNotifier<bool>(false);
          ref.onDispose(onTop.dispose);
          return onTop;
        }),
      ];
      const preset = FormFactorPreset.desktop;
      await pumpNfRouter(
        tester,
        (context) => ProviderScope.containerOf(
          context,
          listen: false,
        ).read(appRouterProvider),
        preset: preset,
        theme: NfTheme.build(device: preset.device),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        above: (app) => ProviderScope(overrides: overrides, child: app),
        around: (router) => BackShortcuts(child: StartupGate(child: router)),
      );
      await tester.pumpAndSettle();
      return startup;
    }

    Future<void> esc(WidgetTester tester) =>
        tester.sendKeyEvent(LogicalKeyboardKey.escape);

    Future<void> altLeft(WidgetTester tester) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    }

    for (final (name, phase) in <(String, StartupPhase)>[
      ('a storage failure', StartupStorageFailed(StateError('x'))),
      (
        'a library from a newer version',
        StartupStorageNewerVersion(StateError('x')),
      ),
    ]) {
      for (final (key, pressKey)
          in <(String, Future<void> Function(WidgetTester))>[
            ('Esc', esc),
            ('Alt+Left', altLeft),
          ]) {
        testWidgets('$key on $name is no error', (tester) async {
          final startup = await pumpReadyShell(tester);
          expect(find.text('the shell'), findsOneWidget);
          final router = ProviderScope.containerOf(
            tester.element(find.byType(StartupGate)),
            listen: false,
          ).read(appRouterProvider);
          expect(router.routerDelegate.navigatorKey.currentState, isNotNull);

          startup.emit(phase);
          await tester.pumpAndSettle();
          expect(find.text('the shell'), findsNothing);
          expect(find.byType(StartupFailureView), findsOneWidget);
          // The state the bug needs: a router that has a location and no
          // navigator.
          expect(router.routerDelegate.currentConfiguration.isNotEmpty, isTrue);
          expect(router.routerDelegate.navigatorKey.currentState, isNull);

          await pressKey(tester);
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.byType(StartupFailureView), findsOneWidget);
        });
      }
    }

    testWidgets('and the app that comes back goes back as it did', (
      tester,
    ) async {
      // Retry succeeds: the router is mounted again, and a Back at the root of
      // its only tab pops nothing, as before.
      final startup = await pumpReadyShell(tester);
      startup.emit(StartupStorageFailed(StateError('x')));
      await tester.pumpAndSettle();
      await esc(tester);
      await tester.pump();
      expect(tester.takeException(), isNull);

      startup.emit(const StartupReady());
      await tester.pumpAndSettle();
      expect(find.text('the shell'), findsOneWidget);
      await esc(tester);
      await tester.pump();
      expect(tester.takeException(), isNull);
      expect(find.text('the shell'), findsOneWidget);
    });
  });

  // The last group: from here on a text is as wide as on a device.
  group('what became of a reset can be read whole:', () {
    setUpAll(loadAppTestFonts);
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.tv,
    ]) {
      for (final outcome in ResetOutcome.values) {
        testWidgets('${outcome.name}, ${preset.name}', (tester) async {
          await host(
            tester,
            preset: preset,
            reset: AppReset(clearData: (_) async {})..leave(outcome),
          );
          await settle(tester);
          final toast = (NfToasts.of(
            tester.element(find.byType(StartupGate)),
          ) as NfToastController).current!;
          for (final text in [?toast.title, toast.message]) {
            final drawn = tester.renderObject<RenderParagraph>(
              find.descendant(
                of: find.text(text),
                matching: find.byType(RichText),
              ),
            );
            expect(drawn.didExceedMaxLines, isFalse, reason: text);
          }
          await tester.pump(const Duration(seconds: 9));
          await settle(tester);
        });
      }
    }
  });
}
