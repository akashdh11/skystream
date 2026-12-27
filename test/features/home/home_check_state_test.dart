// A site's check in Home's way (plan 3I, decision 23), as Home shows it: which
// state each check makes, over nothing and over rows; its words and buttons;
// that it is heard once and draws no frame at rest; and a remote's focus as the
// check goes on. The feed is held at what a case gives. Every provider, title
// and host is made up.
import 'dart:ui' show SemanticsFlag;

import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show AsyncData;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusStop,
        NfArtworkScope,
        NfButton,
        NfButtonStyle,
        NfEmptyState,
        PassThroughArtworkUrlResolver;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show HostCheckState, hostChecksProvider;
import 'package:skystream/common/home/home_check.dart';
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart' show HomeProviders;
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/home/application/home_entry.dart'
    show homeEntryStopOf;
import 'package:skystream/features/home/application/home_view_state.dart';
import 'package:skystream/features/home/home.dart';

import '../../common/home/support/home_fakes.dart'
    show FakeHostChecks, alphaBase;
import '../../support/app_golden.dart';
import '../../support/pump_router_app.dart';
import '../../support/silent_cache_manager.dart';
import 'support/home_screen_fakes.dart';

const _site = 'check.home.test';

final _chosen = HomeChosen(alphaBase.id);

/// A view listing `Alpha` alone.
const _listed = AsyncData(HomeProviders([alphaBase]));

/// Home of Alpha with no title: its load, in [phase], met a check in [state].
HomeFeedShown _met(
  HostCheckState state, {
  HomeFeedPhase phase = HomeFeedPhase.failed,
  bool canUpdate = false,
}) => HomeFeedShown(
  providerId: alphaBase.id,
  name: alphaBase.name,
  provider: alphaBase,
  phase: phase,
  failure: phase == HomeFeedPhase.failed ? _reasonOf(state) : null,
  check: _checkIn(state, canUpdate: canUpdate),
);

HomeCheck _checkIn(HostCheckState state, {bool canUpdate = false}) => HomeCheck(
  _site,
  state,
  canUpdate: canUpdate,
  elsewhere: state == HostCheckState.sentElsewhere ? 'other.test' : null,
);

/// What the feed gives for a load that ended on a check in [state].
FailureReason _reasonOf(HostCheckState state) =>
    _checkIn(state).open ? FailureReason.needsCheck : FailureReason.other;

HomeViewState _viewOf(HomeFeedShown feed) => homeViewStateOf(
  choice: _chosen,
  view: _listed,
  feed: feed,
  continueWatching: const AsyncData([]),
  safeStart: false,
);

/// The ids of the state's buttons, in order.
List<String> _buttons(WidgetTester tester) => [
  for (final stop in tester.widgetList<FocusStop>(find.byType(FocusStop)))
    if (stop.id case final id
        when id == 'home-verify' ||
            id == 'home-update-browser' ||
            id == 'home-retry' ||
            id == 'home-choose-provider')
      id,
];

NfButton _button(WidgetTester tester, String label) =>
    tester.widget(find.widgetWithText(NfButton, label));

void main() {
  test('with nothing shown a check is the state, while the load runs and once '
      'it ended; each names its first stop', () {
    for (final (state, stop) in [
      (HostCheckState.checking, 'home-hero.art'),
      (HostCheckState.needsPerson, 'home-verify'),
      (HostCheckState.opening, 'home-verify'),
      (HostCheckState.stillNotCleared, 'home-verify'),
      (HostCheckState.keepsAsking, 'home-verify'),
      (HostCheckState.unreachable, 'home-retry'),
      (HostCheckState.blocked, 'home-retry'),
      (HostCheckState.sentElsewhere, 'home-retry'),
      (HostCheckState.outdated, 'home-retry'),
      (HostCheckState.ineffective, 'home-retry'),
    ]) {
      for (final phase in [HomeFeedPhase.loading, HomeFeedPhase.failed]) {
        final view = _viewOf(_met(state, phase: phase));
        final why = '${state.name}, ${phase.name}';
        expect(view.body, HomeCheckBody('Alpha', _checkIn(state)), reason: why);
        expect(homeEntryStopOf(view), stop, reason: why);
      }
    }
  });

  test('over rows Verify shows while the check waits on a person, a load goes '
      'on while it is tried by itself, and a bad end is a failed update', () {
    const verify = HomeStatus(HomeStatusKind.check, host: _site);
    const loading = HomeStatus(HomeStatusKind.loading);
    const failed = HomeStatus(HomeStatusKind.updateFailed);
    for (final (state, whileLoading, ended) in [
      (HostCheckState.checking, loading, loading),
      (HostCheckState.needsPerson, verify, verify),
      (HostCheckState.opening, verify, verify),
      (HostCheckState.stillNotCleared, verify, verify),
      (HostCheckState.keepsAsking, verify, verify),
      (HostCheckState.unreachable, loading, failed),
      (HostCheckState.blocked, loading, failed),
      (HostCheckState.ineffective, loading, failed),
    ]) {
      for (final (phase, status) in [
        (HomeFeedPhase.loading, whileLoading),
        (HomeFeedPhase.failed, ended),
      ]) {
        final met = _met(state, phase: phase);
        final view = _viewOf(
          HomeFeedShown(
            providerId: met.providerId,
            name: met.name,
            provider: met.provider,
            phase: phase,
            failure: met.failure,
            check: met.check,
            sections: rowsFeed(sections: 2, items: 3).sections,
          ),
        );
        expect(
          (view.body as HomeRowsBody).status,
          status,
          reason: '${state.name}, ${phase.name}',
        );
      }
    }
  });

  testWidgets(
    'it says what goes on with the site, or how its check ended, with '
    'the buttons that help; none moves at rest',
    (tester) async {
      for (final (state, title, line, buttons) in [
        (
          HostCheckState.checking,
          'Checking $_site automatically…',
          'Alpha',
          <String>[],
        ),
        (
          HostCheckState.needsPerson,
          '$_site needs a quick check',
          'Alpha',
          ['home-verify', 'home-retry'],
        ),
        (
          HostCheckState.opening,
          "Opening $_site's check…",
          'Alpha',
          ['home-verify', 'home-retry'],
        ),
        (
          HostCheckState.stillNotCleared,
          '$_site needs a quick check',
          'Alpha',
          ['home-verify', 'home-retry'],
        ),
        (
          HostCheckState.keepsAsking,
          _site,
          'This site keeps asking. Try later, or without a VPN.',
          ['home-verify', 'home-retry'],
        ),
        (
          HostCheckState.unreachable,
          _site,
          "Couldn't reach the site",
          ['home-retry'],
        ),
        (
          HostCheckState.blocked,
          _site,
          'Blocked by the site; try without a VPN',
          ['home-retry'],
        ),
        (
          HostCheckState.sentElsewhere,
          _site,
          'Sends the browser to other.test; the extension may need updating',
          ['home-retry'],
        ),
        (
          HostCheckState.outdated,
          _site,
          "This device's browser is too old for this site's check",
          ['home-retry'],
        ),
      ]) {
        final checks = FakeHostChecks();
        await _pump(tester, _met(state), checks);
        final why = state.name;
        final shown = find.byType(NfEmptyState);
        expect(shown, findsOneWidget, reason: why);
        for (final text in [title, line]) {
          expect(
            find.descendant(of: shown, matching: find.text(text)),
            findsOneWidget,
            reason: '$why: $text',
          );
        }
        expect(_buttons(tester), buttons, reason: why);
        if (buttons.contains('home-verify')) {
          final verify = _button(tester, 'Verify');
          final opening = state == HostCheckState.opening;
          expect(verify.busy, opening, reason: why);
          expect(verify.style, NfButtonStyle.filled, reason: why);
          expect(
            _button(tester, 'Retry').style,
            NfButtonStyle.tonal,
            reason: why,
          );
          await tester.tap(find.text('Verify'));
          await tester.pump();
          expect(checks.verifyCalls, [if (!opening) _site], reason: why);
        } else if (buttons.isNotEmpty) {
          expect(
            _button(tester, 'Retry').style,
            NfButtonStyle.filled,
            reason: why,
          );
        }
        await tester.pumpAndSettle();
        for (var second = 0; second < 5; second++) {
          await tester.pump(const Duration(seconds: 1));
          expect(tester.hasRunningAnimations, isFalse, reason: why);
        }
        expect(tester.takeException(), isNull, reason: why);
      }
    },
  );

  testWidgets('a browser too old for the check that can be updated has Update '
      'before Retry, and a remote starts on it', (tester) async {
    final met = _met(HostCheckState.outdated, canUpdate: true);
    expect(homeEntryStopOf(_viewOf(met)), 'home-update-browser');
    await _pump(tester, met, FakeHostChecks());
    expect(
      find.text("Update Android System WebView to clear this site's check"),
      findsOneWidget,
    );
    expect(_buttons(tester), ['home-update-browser', 'home-retry']);
    expect(_button(tester, 'Update').style, NfButtonStyle.filled);
    expect(_button(tester, 'Retry').style, NfButtonStyle.tonal);
    final asked = <String>[];
    const channel = MethodChannel('skystream/browser_update');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      asked.add(call.method);
      return true;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.tap(find.text('Update'));
    await tester.pump();
    expect(asked, ['open']);
  });

  testWidgets('a screen reader hears it once, as it comes', (tester) async {
    final handle = tester.ensureSemantics();
    await _pump(tester, _met(HostCheckState.checking), FakeHostChecks());
    final heard = find.semantics
        .byPredicate((node) => node.label.contains(_site))
        .evaluate()
        .toList();
    expect(heard, hasLength(1));
    expect(heard.single.label, contains('Alpha'));
    // ignore: deprecated_member_use
    expect(heard.single.hasFlag(SemanticsFlag.isLiveRegion), isTrue);
    handle.dispose();
  });

  testWidgets('TV: focus goes to Verify once the check wants a person, stays '
      'there while its page opens, and goes to Retry when it ends badly', (
    tester,
  ) async {
    final app = await pumpRouterApp(
      tester,
      preset: FormFactorPreset.tv,
      overrides: [
        for (final override in homeScreenOverrides(
          choice: _chosen,
          view: _listed,
          feed: _met(HostCheckState.checking, phase: HomeFeedPhase.loading),
          continueWatching: const [],
        ))
          // The app's own navigator.
          if (override.origin != appNavigatorProvider) override,
        hostChecksProvider.overrideWithValue(FakeHostChecks()),
      ],
    );
    await tester.pumpAndSettle();
    expect(_buttons(tester), isEmpty);
    expectFocus('home-pill');

    final feed = app.container.read(homeFeedProvider.notifier) as FixedHomeFeed;
    Future<void> goesOn(HostCheckState state) async {
      feed.emit(_met(state));
      await tester.pumpAndSettle();
    }

    await goesOn(HostCheckState.needsPerson);
    expectFocus('home-verify');
    final seen = <String?>[];
    void note() => seen.add(focusedStopId());
    FocusManager.instance.addListener(note);
    addTearDown(() => FocusManager.instance.removeListener(note));
    await goesOn(HostCheckState.opening);
    await goesOn(HostCheckState.stillNotCleared);
    expect(seen, isEmpty, reason: 'focus never left Verify');
    expectFocus('home-verify');
    await goesOn(HostCheckState.blocked);
    expect(findStop('home-verify'), findsNothing);
    expectFocus('home-retry');
  });

  testWidgets(
    'TV: after a Retry, a check tried by itself on the way is part of '
    'the load: focus goes to what comes of it, not to the pill',
    (tester) async {
      for (final (last, stop) in [
        (rowsFeed(sections: 2, items: 3, posters: false), 'home-hero.art'),
        (_met(HostCheckState.needsPerson), 'home-verify'),
      ]) {
        final app = await pumpRouterApp(
          tester,
          preset: FormFactorPreset.tv,
          overrides: [
            for (final override in homeScreenOverrides(
              choice: _chosen,
              view: _listed,
              feed: _met(HostCheckState.blocked),
              continueWatching: const [],
            ))
              if (override.origin != appNavigatorProvider) override,
            hostChecksProvider.overrideWithValue(FakeHostChecks()),
          ],
        );
        await tester.pumpAndSettle();
        expectFocus('home-retry');
        await press(tester, 'O');

        final feed =
            app.container.read(homeFeedProvider.notifier) as FixedHomeFeed;
        final loading = HomeFeedShown(
          providerId: alphaBase.id,
          name: alphaBase.name,
          provider: alphaBase,
          phase: HomeFeedPhase.loading,
        );
        for (final next in [
          loading,
          _met(HostCheckState.checking, phase: HomeFeedPhase.loading),
          if (last.sections.isNotEmpty) loading,
          last,
        ]) {
          feed.emit(next);
          await tester.pumpAndSettle();
        }
        expectFocus(stop);
      }
    },
  );
}

/// A picker that closes with no pick.
Future<ProviderPick?> _dismissed(
  BuildContext context, {
  required HomeChoiceState choice,
}) async => null;

Future<void> _pump(
  WidgetTester tester,
  HomeFeedShown feed,
  FakeHostChecks checks,
) async {
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: const HomeScreen(openPicker: _dismissed),
    ),
    overrides: [
      ...homeScreenOverrides(
        choice: _chosen,
        view: _listed,
        feed: feed,
        continueWatching: const [],
      ),
      hostChecksProvider.overrideWithValue(checks),
    ],
  );
  await tester.pump();
}
