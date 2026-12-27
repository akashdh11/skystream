/// When and how the app says what the import from version 2 couldn't bring over
/// (plan 7A, R7 to R9): once, at rest, before the update prompt. What the
/// importer calls missing is packages/sky_data's to test.
library;

import 'dart:async';

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'
    show Consumer, ProviderContainer, ProviderScope, WidgetRef;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfAlert, NfAlertAction, NfButton, confirmNf, showNfAlert;
import 'package:sky_core/sky_core.dart' show IdleTask;
import 'package:sky_data/sky_data.dart'
    show
        ImportMissing,
        ImportRetry,
        ImportStep,
        PrefKeys,
        Preferences,
        Profile,
        V2ImportTrouble,
        V2Importer;
import 'package:sky_test/sky_test.dart';
import 'package:skystream/app/background/app_idle_scheduler_provider.dart'
    show appIdleSchedulerProvider;
import 'package:skystream/app/background/idle_scheduler.dart';
import 'package:skystream/app/router/player_on_top.dart'
    show playerOnTopProvider;
import 'package:skystream/app/shell/import_news.dart';
import 'package:skystream/app/shell/import_news_alert.dart';
import 'package:skystream/app/shell/update_prompt.dart';
import 'package:skystream/common/app_info/app_version.dart'
    show keptAppVersionProvider;
import 'package:skystream/common/data/data_providers.dart'
    show openProfileIdProvider, preferencesProvider, v2ImporterProvider;
import 'package:skystream/common/navigation/root_navigator_key.dart'
    show rootNavigatorKey;
import 'package:skystream/common/tracking/tracker.dart' show Tracker;
import 'package:skystream/common/tracking/tracker_sessions.dart'
    show trackerSessionsProvider;
import 'package:skystream/core/utils/app_utils.dart' show AppUtils;
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../common/tracking/support/session_rig.dart';
import '../../support/app_golden.dart' show loadAppTestFonts;
import '../../support/fake_updates.dart';
import '../../support/pump_router_app.dart';
import '../../support/recording_idle_scheduler.dart';
import '../support/test_preferences.dart';

final AppLocalizations _l10n = AppLocalizationsEn();
final Finder _alert = find.byType(NfAlert);

const _lost = ImportMissing(signInsLost: true);
const _parts = ImportMissing(steps: {ImportStep.downloads, ImportStep.history});
const _everything = ImportMissing(
  steps: {...ImportStep.values},
  extensionsToInstall: 12,
  signInsLost: true,
);

final class _Importer extends Fake implements V2Importer {
  _Importer(this.answer, {this.done = true});

  /// What is missing, or an error to throw.
  Object answer;
  bool done;
  int asked = 0;

  /// What the answer waits for, when it is set.
  Completer<void>? held;

  /// What a try does, one after the other.
  final List<Future<ImportRetry>> tries = [];

  @override
  bool peekDone() => done;

  @override
  Future<ImportRetry> tryAgain() => tries.removeAt(0);

  @override
  Future<ImportMissing> missing() async {
    asked++;
    await held?.future;
    return switch (answer) {
      final ImportMissing missing => missing,
      final Object error => throw error,
    };
  }
}

/// The app's scheduler, which hands everything to a recording one.
final class _AppIdle extends Fake implements AppIdleScheduler {
  _AppIdle(this._idle);

  final RecordingIdleScheduler _idle;

  @override
  void schedule(IdleTask task) => _idle.schedule(task);

  @override
  void cancel(String id) => _idle.cancel(id);
}

void main() {
  setUpAll(loadAppTestFonts);

  late ValueNotifier<bool> playerOnTop;
  late AppIdleScheduler scheduler;
  late Preferences settings;
  late bool? isSignedIn;
  late bool isFirstProfile;

  setUp(() {
    isFirstProfile = true;
    playerOnTop = ValueNotifier(false);
    isSignedIn = false;
  });
  tearDown(() => playerOnTop.dispose());

  /// The app on its first screen, after start-up has begun the news.
  Future<ImportNews> start(
    WidgetTester tester,
    _Importer importer, {
    FormFactorPreset preset = FormFactorPreset.phonePortrait,
    FakeUpdates? updates,
    ValueNotifier<Locale>? locale,
    bool told = false,
  }) async {
    final foreground = ValueNotifier(true);
    scheduler = AppIdleScheduler(
      foreground: foreground,
      playerOnTop: playerOnTop,
    );
    addTearDown(foreground.dispose);
    addTearDown(scheduler.dispose);
    await pumpRouterApp(
      tester,
      preset: preset,
      locale: locale,
      overrides: [
        ...(updates ?? FakeUpdates()).overrides(),
        playerOnTopProvider.overrideWithValue(playerOnTop),
        appIdleSchedulerProvider.overrideWithValue(scheduler),
        keptAppVersionProvider.overrideWith((ref) async => '3.0.0 +120'),
      ],
    );
    final app = ProviderScope.containerOf(
      tester.element(find.byType(Navigator).first),
    );
    settings = app.read(preferencesProvider);
    if (told) await settings.set(PrefKeys.v2ImportTold, true);
    // Not the first launch, in which the update prompt waits.
    await settings.set(PrefKeys.hasLaunched, true);
    final news = ImportNews(
      settings: settings,
      importer: () => importer,
      isFirstProfile: () => isFirstProfile,
      isSignedIn: () async => isSignedIn,
      scheduler: scheduler,
      context: () => rootNavigatorKey.currentContext,
    );
    addTearDown(news.dispose);
    news.start();
    if (updates != null) app.read(updatePromptProvider).start(hasV2Data: true);
    await tester.pump();
    return news;
  }

  /// Nobody presses anything for [time].
  Future<void> rest(
    WidgetTester tester, [
    Duration time = const Duration(milliseconds: 2100),
  ]) async {
    await tester.pump(time);
    await tester.pumpAndSettle();
    // The half second in which it takes no press.
    await tester.pump(const Duration(milliseconds: 600));
  }

  Future<void> press(WidgetTester tester, String label) async {
    await tester.tap(find.widgetWithText(NfButton, label));
    await tester.pumpAndSettle();
  }

  bool told() => settings.peek(PrefKeys.v2ImportTold);

  testWidgets('what is missing is told at rest, and never again', (
    tester,
  ) async {
    final importer = _Importer(_parts);
    final news = await start(tester, importer);
    await tester.pump(const Duration(milliseconds: 1500));
    expect(_alert, findsNothing);
    await rest(tester);
    expect(find.text(_l10n.importNewsTitle), findsOneWidget);
    expect(told(), isFalse, reason: 'an app that ends here says it again');

    await press(tester, _l10n.migrationNotNow);
    expect(_alert, findsNothing);
    expect(told(), isTrue);

    news.start();
    await rest(tester, const Duration(minutes: 2));
    expect(_alert, findsNothing);
    expect(importer.asked, 1);
  });

  testWidgets('Back closes it as "Not now" does; a tap beside it does not', (
    tester,
  ) async {
    await start(tester, _Importer(_parts));
    await rest(tester);
    await tester.tapAt(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(_alert, findsOneWidget);
    expect(told(), isFalse);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(_alert, findsNothing);
    expect(told(), isTrue);
  });

  testWidgets('its first half second takes no press: that was meant for the '
      'page below', (tester) async {
    await start(tester, _Importer(_parts));
    for (var i = 0; i < 40 && _alert.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 100));
    for (final label in [_l10n.migrationNotNow, _l10n.migrationTryAgain]) {
      await tester.tap(find.widgetWithText(NfButton, label));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(_alert, findsOneWidget);
    expect(told(), isFalse);
    await tester.pump(const Duration(milliseconds: 600));
    await press(tester, _l10n.migrationNotNow);
    expect(_alert, findsNothing);
  });

  testWidgets('with nothing missing nobody hears of it, and no later start '
      'asks', (tester) async {
    final importer = _Importer(const ImportMissing());
    final news = await start(tester, importer);
    await rest(tester);
    expect(_alert, findsNothing);
    expect(told(), isTrue);

    news.start();
    await rest(tester);
    expect(importer.asked, 1);
  });

  testWidgets('a start after it was told asks nothing', (tester) async {
    final importer = _Importer(_parts);
    await start(tester, importer, told: true);
    await rest(tester);
    expect(_alert, findsNothing);
    expect(importer.asked, 0);
  });

  testWidgets('an import that was put off has nothing to tell yet', (
    tester,
  ) async {
    final importer = _Importer(_parts, done: false);
    await start(tester, importer);
    await rest(tester, const Duration(minutes: 2));
    expect(_alert, findsNothing);
    expect(importer.asked, 0);
    expect(told(), isFalse);
  });

  testWidgets(
    'another profile hears nothing of it, and the first one does when '
    'it opens',
    (tester) async {
      isFirstProfile = false;
      final news = await start(tester, _Importer(_parts));
      await rest(tester, const Duration(minutes: 2));
      expect(_alert, findsNothing);
      expect(told(), isFalse);

      isFirstProfile = true;
      news.start();
      await rest(tester);
      expect(_alert, findsOneWidget);
    },
  );

  testWidgets('what could not be read is asked again at the next start', (
    tester,
  ) async {
    await start(tester, _Importer(StateError('no')));
    await rest(tester);
    expect(_alert, findsNothing);
    expect(told(), isFalse);
  });

  testWidgets('it waits for a dialog and for the player', (tester) async {
    playerOnTop.value = true;
    await start(tester, _Importer(_parts));
    await rest(tester, const Duration(minutes: 2));
    expect(_alert, findsNothing);

    unawaited(
      confirmNf(
        rootNavigatorKey.currentContext!,
        title: 'A question',
        confirmLabel: 'Yes',
      ),
    );
    playerOnTop.value = false;
    await rest(tester);
    expect(find.text(_l10n.importNewsTitle), findsNothing);
    await press(tester, 'Yes');
    await rest(tester, const Duration(seconds: 31));
    expect(find.text(_l10n.importNewsTitle), findsOneWidget);
  });

  testWidgets('a film that begins while the answer is on its way is not '
      'covered', (tester) async {
    final importer = _Importer(_parts)..held = Completer<void>();
    await start(tester, importer);
    await rest(tester);
    expect(importer.asked, 1);
    playerOnTop.value = true;
    importer.held!.complete();
    await rest(tester, const Duration(minutes: 2));
    expect(_alert, findsNothing);
    playerOnTop.value = false;
    await rest(tester, const Duration(seconds: 31));
    expect(_alert, findsOneWidget);
  });

  testWidgets('a remote alone closes it: OK has the focus', (tester) async {
    await start(
      tester,
      _Importer(const ImportMissing(extensionsToInstall: 2)),
      preset: FormFactorPreset.tv,
    );
    await rest(tester);
    expect(_alert, findsOneWidget);
    expect(find.text(_l10n.migrationTryAgain), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(_alert, findsNothing);
    expect(told(), isTrue);
  });

  group('"Try again"', () {
    late int restarts;
    setUp(() {
      restarts = 0;
      AppUtils.setRestartFunction(([_]) => restarts++);
      addTearDown(() => AppUtils.setRestartFunction(([_]) {}));
    });

    /// Until the app's pages have gone, which comes before it starts anew.
    ///
    /// `runApp` lets this test go on before it is through itself: only real time
    /// has it end, and ask for the frame that it waits for.
    Future<void> pagesGo(WidgetTester tester) async {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
    }

    testWidgets('by a remote alone: nothing closes it while it tries, then it '
        'says that all is here, and the app starts anew', (tester) async {
      final importer = _Importer(_parts);
      final trying = Completer<ImportRetry>();
      importer.tries.add(trying.future);
      await start(tester, importer, preset: FormFactorPreset.tv);
      await rest(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pump(const Duration(milliseconds: 100));
      expect(importer.tries, isEmpty);
      // A second press, Back and "Not now" do nothing now.
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.binding.handlePopRoute();
      await tester.tap(find.widgetWithText(NfButton, _l10n.migrationNotNow));
      await tester.pump(const Duration(milliseconds: 500));
      expect(_alert, findsOneWidget);
      expect(told(), isFalse);

      trying.complete(
        ImportRetry(
          missing: const ImportMissing(),
          brought: _parts.steps,
          hasChanged: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(_l10n.importNewsDone), findsOneWidget);
      expect(find.text(_l10n.importNewsStartsAnew), findsOneWidget);
      expect(find.text(_l10n.migrationTryAgain), findsNothing);
      expect(restarts, 0, reason: 'nobody has read it yet');

      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(told(), isTrue);
      await pagesGo(tester);
      expect(restarts, 1);
    });

    testWidgets('that brings nothing says so, and can be pressed '
        'again', (tester) async {
      final importer = _Importer(_parts);
      importer.tries.addAll([
        Future.value(const ImportRetry(missing: _parts)),
        Future.value(
          const ImportRetry(missing: _parts, trouble: V2ImportTrouble.noRoom),
        ),
      ]);
      await start(tester, importer);
      await rest(tester);
      await press(tester, _l10n.migrationTryAgain);
      expect(find.text(_l10n.importNewsNotThisTime), findsOneWidget);
      expect(find.textContaining('Downloads'), findsOneWidget);
      await press(tester, _l10n.migrationTryAgain);
      expect(find.text(_l10n.migrationNoRoom), findsOneWidget);
      expect(find.textContaining(_l10n.migrationNoRoomOnly), findsOneWidget);
      await press(tester, _l10n.migrationNotNow);
      expect(_alert, findsNothing);
      expect((told(), restarts), (true, 0));
    });

    testWidgets('that brings a part names what is missing still, and Back '
        'starts the app anew too', (tester) async {
      final importer = _Importer(_parts);
      importer.tries.add(
        Future.value(
          const ImportRetry(
            missing: ImportMissing(steps: {ImportStep.downloads}),
            brought: {ImportStep.history},
            hasChanged: true,
            trouble: V2ImportTrouble.other,
          ),
        ),
      );
      await start(tester, importer);
      await rest(tester);
      await press(tester, _l10n.migrationTryAgain);
      expect(find.text(_l10n.importNewsTitle), findsOneWidget);
      expect(
        find.text('Downloads\n\n${_l10n.importNewsStartsAnew}'),
        findsOneWidget,
      );
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect((told(), restarts), (true, 1));
    });

    testWidgets('that brings an older copy of a part does not call it '
        'all', (tester) async {
      final importer = _Importer(_parts);
      importer.tries.add(
        Future.value(
          ImportRetry(
            missing: const ImportMissing(),
            brought: _parts.steps,
            notWhole: const {ImportStep.history},
            hasChanged: true,
          ),
        ),
      );
      await start(tester, importer);
      await rest(tester);
      await press(tester, _l10n.migrationTryAgain);
      expect(find.text(_l10n.importNewsTitle), findsOneWidget);
      expect(
        find.text('Watch history\n\n${_l10n.importNewsStartsAnew}'),
        findsOneWidget,
      );
      expect(find.text(_l10n.migrationTryAgain), findsNothing);
    });

    testWidgets('starts the app anew though nobody could note that it was '
        'told', (tester) async {
      final importer = _Importer(_parts);
      importer.tries.add(
        Future.value(
          const ImportRetry(
            missing: ImportMissing(),
            brought: {ImportStep.history},
            hasChanged: true,
          ),
        ),
      );
      await start(tester, importer);
      Object? refused;
      unawaited(
        showImportNews(
          rootNavigatorKey.currentContext!,
          ImportNewsLines.ofParts(_parts.steps),
          isAskedFor: true,
          tryAgain: importer.tryAgain,
          onRead: () async => throw StateError('no room'),
        ).catchError((Object error) => refused = error),
      );
      await tester.pumpAndSettle();
      await press(tester, _l10n.migrationTryAgain);
      await press(tester, _l10n.ok);
      await pagesGo(tester);
      expect((refused is StateError, restarts), (true, 1));
    });

    test('names the extensions to install again beside what came', () {
      const retry = ImportRetry(
        missing: ImportMissing(extensionsToInstall: 3),
        brought: {ImportStep.extensions},
        hasChanged: true,
      );
      final parts = ImportNewsLines.ofParts(const {ImportStep.extensions});
      expect(parts.after(retry, _l10n), (
        title: _l10n.importNewsTitle,
        body:
            '3 extensions have to be installed again, under Settings.\n\n'
            '${_l10n.importNewsStartsAnew}',
      ));
    });
  });

  testWidgets('while nobody can say who is signed in, the rest is told, and '
      'lost sign-ins alone wait for the next start', (tester) async {
    isSignedIn = null;
    final importer = _Importer(_lost);
    final news = await start(tester, importer);
    await rest(tester, const Duration(minutes: 2));
    expect(_alert, findsNothing);
    expect(told(), isFalse);
    expect(importer.asked, 1);

    // The next start, on which the device's store answers.
    isSignedIn = false;
    news.start();
    await rest(tester);
    expect(find.textContaining('If you were signed in'), findsOneWidget);
  });

  testWidgets('what is missing beside the sign-ins is told without them while '
      'nobody can say', (tester) async {
    isSignedIn = null;
    await start(tester, _Importer(_everything));
    await rest(tester);
    expect(find.textContaining('Bookmarks'), findsOneWidget);
    expect(find.textContaining('If you were signed in'), findsNothing);
  });

  // The app's own provider over its own sessions: right after the import v2's
  // sign-in has no mark yet, and only a look finds it.
  for (final looked in [false, true]) {
    sessionTest(
      'somebody whose sign-in came over isn\'t told to sign in '
      'again${looked ? '' : ', though nobody has looked for it yet'}',
      () async {
        final rig = await SessionRig.signedIn(Tracker.simkl, looked: looked);
        final prefs = await testPreferences();
        final idle = RecordingIdleScheduler();
        final container = ProviderContainer(
          overrides: [
            preferencesProvider.overrideWithValue(prefs),
            v2ImporterProvider.overrideWithValue(_Importer(_lost)),
            trackerSessionsProvider.overrideWithValue(rig.sessions),
            appIdleSchedulerProvider.overrideWithValue(_AppIdle(idle)),
          ],
        );
        addTearDown(container.dispose);
        container.read(importNewsProvider).start();
        await idle.run(idle.scheduled.single.id);
        expect(prefs.peek(PrefKeys.v2ImportTold), isTrue);
        expect(idle.scheduled, hasLength(1), reason: 'it has nothing to tell');
      },
    );
  }

  testWidgets('a newer version found at the same start waits until it is '
      'closed', (tester) async {
    await start(
      tester,
      _Importer(_parts),
      updates: FakeUpdates.newer(releaseOf('v3.1.0')),
    );
    await rest(tester, const Duration(seconds: 40));
    expect(_alert, findsOneWidget);
    expect(find.text(_l10n.importNewsTitle), findsOneWidget);
    await press(tester, _l10n.migrationNotNow);
    await rest(tester, const Duration(seconds: 31));
    expect(find.text(_l10n.updateAvailableTag('v3.1.0')), findsOneWidget);
  });

  group('the row in Settings', () {
    Future<Set<ImportStep>> partsLeft(
      _Importer importer, {
      String profile = Profile.firstId,
    }) {
      final container = ProviderContainer(
        overrides: [
          v2ImporterProvider.overrideWithValue(importer),
          openProfileIdProvider.overrideWithValue(profile),
        ],
      );
      addTearDown(container.dispose);
      return container.read(importPartsLeftProvider.future);
    }

    test('is for what is missing once the import is over, in the profile that '
        'got it', () async {
      expect(await partsLeft(_Importer(_parts)), _parts.steps);
      expect(await partsLeft(_Importer(_lost)), isEmpty);
      expect(await partsLeft(_Importer(_parts, done: false)), isEmpty);
      expect(await partsLeft(_Importer(_parts), profile: 'f' * 32), isEmpty);
    });

    testWidgets('asks before it tries, and takes a press at once', (
      tester,
    ) async {
      final importer = _Importer(_parts);
      importer.tries.add(Future.value(const ImportRetry(missing: _parts)));
      await pumpRouterApp(
        tester,
        overrides: [
          ...FakeUpdates().overrides(),
          v2ImporterProvider.overrideWithValue(importer),
          keptAppVersionProvider.overrideWith((ref) async => '3.0.0 +120'),
        ],
      );
      late WidgetRef ref;
      late BuildContext page;
      unawaited(
        showNfAlert<void>(
          rootNavigatorKey.currentContext!,
          builder: (_) => Consumer(
            builder: (context, own, _) {
              ref = own;
              page = context;
              own.watch(importPartsLeftProvider);
              return NfAlert(
                title: 'The page',
                actions: [NfAlertAction(id: 'x', label: 'x', onPressed: () {})],
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      unawaited(askImportAgain(page, ref));
      await tester.pumpAndSettle();
      expect(importer.tries, hasLength(1), reason: 'nobody has said yes');
      await press(tester, _l10n.migrationTryAgain);
      expect(importer.tries, isEmpty);
      expect(find.text(_l10n.importNewsNotThisTime), findsOneWidget);
      await press(tester, _l10n.migrationNotNow);
      expect(find.text(_l10n.importNewsNotThisTime), findsNothing);

      // A part can be settled with nothing to bring. The row goes all the same.
      importer
        ..answer = const ImportMissing()
        ..tries.add(
          Future.value(
            const ImportRetry(
              missing: ImportMissing(),
              brought: {ImportStep.history},
            ),
          ),
        );
      expect(ref.read(importPartsLeftProvider).value, isNotEmpty);
      unawaited(askImportAgain(page, ref));
      await tester.pumpAndSettle();
      await press(tester, _l10n.migrationTryAgain);
      expect(find.text(_l10n.importNewsDone), findsOneWidget);
      await press(tester, _l10n.ok);
      expect(ref.read(importPartsLeftProvider).value, isEmpty);
    });
  });

  group('what it says', () {
    String? of(ImportMissing missing, {bool isSignedIn = false}) =>
        ImportNewsLines.of(missing, isSignedIn: isSignedIn)?.text(_l10n);

    test('the parts, in the order of the steps, and that they are still '
        'there', () {
      expect(
        of(_parts),
        "Watch history\nDownloads\n\nThe old version's data is still on this "
        'device. Try again now, or later under Settings, App data & developer.',
      );
      expect(
        of(const ImportMissing(steps: {ImportStep.library})),
        "Bookmarks\n\nThe old version's data is still on this device. Try "
        'again now, or later under Settings, App data & developer.',
      );
    });

    test('the extensions to install again, and where', () {
      expect(
        of(const ImportMissing(extensionsToInstall: 3)),
        '3 extensions have to be installed again, under Settings.',
      );
      expect(
        of(const ImportMissing(extensionsToInstall: 1)),
        '1 extension has to be installed again, under Settings.',
      );
    });

    test('lost sign-ins, only while nobody is signed in', () {
      expect(
        of(_lost),
        'If you were signed in to trackers, sign in again under Settings, Accounts.',
      );
      expect(of(_lost, isSignedIn: true), isNull);
    });

    test('where to sign in, when the sign-ins are a part that is missing and '
        'nobody is signed in', () {
      const missing = ImportMissing(steps: {ImportStep.secrets});
      const signIn = 'If you were signed in to trackers';
      expect(of(missing), allOf(startsWith('Sign-ins\n'), contains(signIn)));
      expect(of(missing, isSignedIn: true), isNot(contains(signIn)));
      expect(of(_parts), isNot(contains(signIn)));
    });

    test('nothing when nothing is missing', () {
      expect(of(const ImportMissing()), isNull);
    });

    test('all of it at once, each on its own', () {
      expect(of(_everything)!.split('\n\n'), hasLength(4));
    });
  });

  for (final (preset, scale, language) in [
    (FormFactorPreset.phonePortrait, 2.0, 'en'),
    (FormFactorPreset.phonePortrait, 2.0, 'kn'),
    (FormFactorPreset.phonePortrait, 2.0, 'ar'),
    (FormFactorPreset.phoneLandscape, 2.0, 'en'),
    (FormFactorPreset.phoneLandscape, 2.0, 'hi'),
    (FormFactorPreset.phoneLandscape, 2.0, 'kn'),
    (FormFactorPreset.tv, 2.0, 'en'),
    (FormFactorPreset.tv, 2.0, 'kn'),
    (FormFactorPreset.desktopNarrow, 1.0, 'hi'),
  ]) {
    testWidgets('all of it fits ${preset.name} at $scale in $language, with '
        'the buttons in sight', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final locale = ValueNotifier(Locale(language));
      addTearDown(locale.dispose);
      await start(
        tester,
        _Importer(_everything),
        preset: preset,
        locale: locale,
      );
      await rest(tester);
      final l10n = lookupAppLocalizations(Locale(language));
      final screen = Offset.zero & preset.logicalSize;
      for (final label in [l10n.migrationNotNow, l10n.migrationTryAgain]) {
        final button = tester.getRect(find.widgetWithText(NfButton, label));
        expect(screen.contains(button.topLeft), isTrue);
        expect(screen.contains(button.bottomRight), isTrue);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a screen reader hears the title, the text and the button', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await start(tester, _Importer(_parts));
    await rest(tester);
    final heard = [
      for (final node in tester.semantics.simulatedAccessibilityTraversal())
        node.label,
    ].where((label) => label.isNotEmpty).toList();
    final title = heard.indexWhere((l) => l.contains(_l10n.importNewsTitle));
    final text = heard.indexWhere((l) => l.contains('Watch history'));
    final button = heard.indexWhere((l) => l == _l10n.migrationNotNow);
    expect(title, isNonNegative);
    expect(text, greaterThanOrEqualTo(title));
    expect(button, greaterThan(text));
    semantics.dispose();
  });
}
