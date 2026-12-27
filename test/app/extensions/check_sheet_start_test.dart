// The way from the app's start-up to a site's check on the screen, over the
// app's own clearance (`Clearance.instance`).
//
// From Phase 1 on nobody gave the solver anything that shows a check, so Verify
// did nothing on any page, and no test told: each gave the solver a presenter
// of its own. These give it none. They run the app's own start-up, and are red
// when it no longer hands over the sheet, the device's profile, or what says
// whether the person sees the app.
import 'dart:async';
import 'dart:io';

import 'package:challenge_browser/challenge_browser.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart' show DeviceFacts;
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/common/extensions/host_checks.dart';
import 'package:skystream/core/network/clearance/clearance.dart';
import 'package:skystream/core/network/clearance/clearance_solver.dart';
import 'package:skystream/core/network/clearance/clearance_store.dart';
import 'package:skystream/core/network/clearance/site_keys.dart';
import 'package:skystream/core/providers/device_info_provider.dart';
import 'package:skystream/features/player/application/film_window.dart';
import 'package:skystream/features/player/application/player_small_window.dart';

import '../../core/network/clearance/fakes.dart';
import '../../features/extensions/support/cloudstream_page_fakes.dart'
    show answerChallengeHost, recordPlatformViews;
import '../support/app_test_overrides.dart';

const _paths = MethodChannel('plugins.flutter.io/path_provider');

/// What the clearance asks the platform's browser once its solver is there.
const _abilities =
    'dev.flutter.pigeon.challenge_browser.PageHostApi.capabilities';

const _tv = DeviceFacts(
  isTv: true,
  isDesktopOs: false,
  osLowRamFlag: true,
  is32BitUserland: false,
  totalRamMb: 1024,
);

/// The profile of a weak TV.
final _lowEnd = deviceProfileProvider.overrideWithValue(
  const AsyncData(
    DeviceProfile(isTv: true, physicalRamMb: 1024, tier: DeviceTier.low),
  ),
);

/// A film's window that stands before the app's.
Future<FilmWindow> _filmInFront() async {
  final engine = FakePlayerEngine(
    capabilities: FakePlayerEngine.everything.copyWith(
      ownsWindow: true,
      controlsDrawnByEngine: true,
    ),
  );
  final film = FilmWindow(engine);
  await film.begin();
  engine.becomeReady(duration: const Duration(minutes: 1));
  return film;
}

/// A solver that is there before the app starts, as in a launch whose clearance
/// loads quickly, with these [pages] for its checks.
Future<ClearanceSolver> _solverFirst(List<FakePage> pages) async {
  final keys = SiteKeys.parse(
    File('assets/clearance/public_suffix_list.dat').readAsStringSync(),
  );
  final store = ClearanceStore();
  final solver = ClearanceSolver(
    store: store,
    siteKeys: keys,
    openPage: PageFactory(pages).call,
  );
  addTearDown(solver.dispose);
  Clearance.instance.debugUse(store: store, siteKeys: keys, solver: solver);
  return solver;
}

/// Runs a second of frames: a check's page comes, and its sheet up.
Future<void> _run(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

ProviderContainer _containerOf(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(Navigator).first));

void main() {
  // First: the app's clearance is one object, and loads once.
  testWidgets('the solver that the app builds itself gets the sheet and the '
      "device's profile from the start-up, though it is built after it; both "
      'hold until the app is gone', (tester) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    final folder = await tester.runAsync(
      () => Directory.systemTemp.createTemp('check_sheet_start_'),
    );
    addTearDown(() => folder!.deleteSync(recursive: true));
    messenger.setMockMethodCallHandler(_paths, (_) async => folder!.path);
    addTearDown(() => messenger.setMockMethodCallHandler(_paths, null));
    // A platform without a browser says so at once.
    messenger.setMockMessageHandler(_abilities, (_) async => null);
    addTearDown(() => messenger.setMockMessageHandler(_abilities, null));

    await pumpApp(tester, facts: _tv, realRouter: true, more: [_lowEnd]);
    expect(Clearance.instance.isReady, isFalse, reason: 'it takes its time');
    // Somebody in the app may have asked for it already. That ask lives in the
    // test's time and reads its files in the real one: both go on by turns.
    unawaited(Clearance.instance.init());
    for (var i = 0; i < 200 && !Clearance.instance.isReady; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump();
    }
    expect(Clearance.instance.isReady, isTrue);
    final solver = Clearance.instance.solver;
    expect(solver.presenter, isNotNull, reason: 'Verify would do nothing');
    expect(solver.appSeen!(), isTrue);
    expect(solver.parallel, ClearanceSolver.lowEndParallel);

    await tester.pumpWidget(const SizedBox());
    expect(solver.presenter, isNull);
    // The database closes its streams a moment later.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('in the running app Verify opens the check on the screen, and '
      'once the site lets the person through the sheet goes by itself and the '
      'page that asked goes on', (tester) async {
    answerChallengeHost();
    recordPlatformViews(tester);
    final page = FakePage(const [
      Step.check(),
    ], browser: await ChallengeBrowser.create());
    await _solverFirst([page]);

    await pumpApp(tester, realRouter: true);
    final checks = _containerOf(tester).read(hostChecksProvider);
    bool? wentOn;
    unawaited(checks.verify('example.com').then((went) => wentOn = went));
    await _run(tester);
    expect(find.byType(ChallengeBrowserView), findsOneWidget);
    expect(
      find.textContaining('example.com checks that you are a person'),
      findsOneWidget,
    );
    expect(wentOn, isNull);

    page.clearNow();
    for (var i = 0; i < 40 && wentOn == null; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(wentOn, isTrue);
    await tester.pumpAndSettle();
    expect(find.byType(ChallengeBrowserView), findsNothing);
    expect(page.disposed, isTrue);
  });

  testWidgets('a solver that is there first hears whether the person sees the '
      "app: not in the background, nor in the small window, nor under a film's "
      'own window', (tester) async {
    final solver = await _solverFirst(const []);
    final film = ValueNotifier<FilmWindow?>(null);
    addTearDown(film.dispose);
    await pumpApp(
      tester,
      realRouter: true,
      more: [filmWindowProvider.overrideWithValue(film)],
    );
    bool seen() => solver.appSeen!();
    expect(seen(), isTrue);

    final small = _containerOf(tester).read(playerSmallWindowProvider);
    small.value = true;
    expect(seen(), isFalse);
    small.value = false;
    expect(seen(), isTrue);

    film.value = await _filmInFront();
    await tester.pump();
    expect(seen(), isFalse);
    film.value = null;
    expect(seen(), isTrue);

    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    expect(seen(), isFalse);
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    expect(seen(), isTrue);
  });

  testWidgets('a check that is on the screen as the app starts again keeps no '
      'later one waiting', (tester) async {
    answerChallengeHost();
    recordPlatformViews(tester);
    final solver = await _solverFirst([
      FakePage(const [Step.check()], browser: await ChallengeBrowser.create()),
      FakePage(const [Step.check()]),
    ]);
    await pumpApp(tester, realRouter: true);
    SolveOutcome? first;
    unawaited(solver.verify('one.com').then((outcome) => first = outcome));
    await _run(tester);
    expect(find.byType(ChallengeBrowserView), findsOneWidget);

    // What the error page's Restart does before it mounts the app again.
    await tester.pumpWidget(const SizedBox());
    await _run(tester);
    expect(first?.result, SolveResult.needsPerson);

    final shown = <String>[];
    solver.presenter =
        ({required page, required site, required cleared}) async {
          shown.add(site);
          return ChallengeSheetResult.closed;
        };
    unawaited(solver.verify('two.com'));
    await _run(tester);
    expect(shown, ['two.com']);
  });
}
