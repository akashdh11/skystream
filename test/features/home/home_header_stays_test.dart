// Home's header on a phone stays at the top as the page scrolls under it, as
// Explore's does (the owner, 26 December 2026): the wordmark, Refresh, Search, the
// provider's pill and the status, on the page's colour once a word of the hero
// would get under them, where three quarters of the window are left for the page.
// In every window with the shell's pill at its top the signs and the provider stand in
// a pill of the page's own beside it, which stays on no ground but its own (the
// owner, 27 December 2026), and hides only as the shell's does
// (test/app/shell/page_pills_test.dart). The status goes with the page there, but on
// a phone held sideways, where it is on the pill's line. On a TV all of it goes.
//
// So the pill can be pressed from anywhere on the page: another provider then
// starts at the page's top.
//
// Where each control stands in the header, and what a status says, are
// home_screen_test's; the sliver itself is band_sliver_test's.
//
// Every provider, title and host is made up.
import 'package:flutter/foundation.dart' show precisionErrorTolerance;
import 'package:flutter/rendering.dart' show RenderSliver;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        FocusEngine,
        FocusMemory,
        NfArtworkScope,
        NfContext,
        NfHero,
        NfPagePill,
        PassThroughArtworkUrlResolver;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, focusedStopId, press;
import 'package:skystream/common/extensions/failure_reason.dart';
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_feed.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/navigation/shell_insets.dart';
import 'package:skystream/common/widgets/band_sliver.dart';
import 'package:skystream/common/widgets/wordmark.dart';
import 'package:skystream/features/home/application/home_view_state.dart'
    show PickedManage, PickedNothing, PickedProvider, ProviderPick;
import 'package:skystream/features/home/home.dart';

import '../../common/home/support/home_fakes.dart'
    show FakeHostChecks, alphaBase;
import '../../support/app_golden.dart';
import '../../support/silent_cache_manager.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/home_screen_fakes.dart';

/// The host whose check wants a person.
const _host = 'check.home.test';

/// Home's feed with its rows, under each thing the status can say, and none.
final _statuses = <String, HomeFeedShown>{
  'no status': rowsFeed(),
  'loading': rowsFeed(phase: HomeFeedPhase.loading),
  'offline': _failed(FailureReason.offline),
  'update failed': _failed(FailureReason.timeout),
  'a check': _failed(FailureReason.needsCheck, host: _host),
};

HomeFeedShown _failed(FailureReason failure, {String? host}) =>
    rowsFeed(phase: HomeFeedPhase.failed, failure: failure, checkHost: host);

/// Home as a case pumped it: its picker answers with the first of `answers`, taken
/// off it, or with nothing.
typedef _Home = ({
  FakeNavigator navigator,
  FixedHomeFeed feed,
  List<int> picks,
  List<ProviderPick> answers,
});

/// Pumps Home, `Alpha` chosen, with [feed], in a window of [size] under a system
/// bar [bar] high and the shell's chrome, at [scale].
Future<_Home> _pump(
  WidgetTester tester, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Size? size,
  double bar = 24,
  double scale = 1,
  Locale? locale,
  HomeFeedState? feed,
}) async {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final padding = FakeViewPadding(top: bar * preset.devicePixelRatio);
  tester.view
    ..viewPadding = padding
    ..padding = padding;
  addTearDown(tester.view.reset);
  final navigator = FakeNavigator();
  final picks = <int>[];
  final answers = <ProviderPick>[];
  await pumpAppScreen(
    tester,
    ShellInsets(
      insets: switch (preset) {
        FormFactorPreset.phonePortrait || FormFactorPreset.desktopNarrow =>
          const EdgeInsetsDirectional.only(bottom: 84),
        FormFactorPreset.phoneLandscape ||
        FormFactorPreset.tabletPortrait ||
        FormFactorPreset.tabletLandscape => EdgeInsetsDirectional.only(
          top: bar + 78,
        ),
        FormFactorPreset.desktop => const EdgeInsetsDirectional.only(top: 80),
        FormFactorPreset.tv => const EdgeInsetsDirectional.only(start: 40),
      },
      child: NfArtworkScope(
        resolver: const PassThroughArtworkUrlResolver(),
        cacheManager: SilentCacheManager(),
        child: HomeScreen(
          openPicker: (context, {required choice}) async {
            picks.add(picks.length);
            return answers.isEmpty ? null : answers.removeAt(0);
          },
        ),
      ),
    ),
    preset: preset,
    locale: locale,
    overrides: [
      ...homeScreenOverrides(
        choice: HomeChosen(alphaBase.id),
        view: const AsyncData(HomeProviders([alphaBase])),
        feed: feed ?? rowsFeed(),
        continueWatching: const [],
        navigator: navigator,
        facts: preset.isTv ? tvMidFacts : homePhoneFacts,
      ),
      hostChecksProvider.overrideWithValue(FakeHostChecks()),
    ],
  );
  if (size != null) {
    tester.view.physicalSize = size * preset.devicePixelRatio;
  }
  await tester.pump();
  await tester.pump();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(HomeScreen)),
    listen: false,
  );
  return (
    navigator: navigator,
    feed: container.read(homeFeedProvider.notifier) as FixedHomeFeed,
    picks: picks,
    answers: answers,
  );
}

/// The page's own scroll.
ScrollPosition _page(WidgetTester tester) => tester
    .state<ScrollableState>(
      find
          .descendant(
            of: find.byType(HomeScreen),
            matching: find.byWidgetPredicate(
              (widget) => widget is Scrollable && widget.axis == Axis.vertical,
            ),
          )
          .first,
    )
    .position;

final _pinned = find.byType(PinnedBandSliver);

/// How far down the window the header's ground reaches.
double _foot(WidgetTester tester) =>
    tester.renderObject<RenderSliver>(_pinned).geometry!.paintExtent;

/// The header's stops that show, and the wordmark on an upright phone.
Map<String, Rect> _parts(WidgetTester tester) => {
  for (final stop in const [
    'home-refresh',
    'home-search',
    'home-pill',
    'home-status-verify',
    'home-status-retry',
  ])
    if (findStop(stop).evaluate().isNotEmpty)
      stop: tester.getRect(findStop(stop)),
  if (find.byType(Wordmark).evaluate().isNotEmpty)
    'the wordmark': tester.getRect(find.byType(Wordmark)),
};

Future<void> _jump(WidgetTester tester, double to) async {
  _page(tester).jumpTo(to);
  await tester.pump();
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets(
    'on an upright phone the header stays at the top with its status as '
    'the page scrolls, on a ground no longer than what it shows, and nothing '
    'is touched through it',
    (tester) async {
      for (final size in const [
        Size(320, 568),
        Size(360, 800),
        Size(390, 844),
        Size(430, 932),
      ]) {
        for (final scale in const [1.0, 2.0]) {
          for (final locale in const [Locale('en'), Locale('ar')]) {
            for (final MapEntry(key: says, value: feed) in _statuses.entries) {
              final why =
                  '${size.width.round()}, ${(scale * 100).round()} %, '
                  '${locale.languageCode}, $says';
              final home = await _pump(
                tester,
                size: size,
                scale: scale,
                locale: locale,
                feed: feed,
              );
              expect(_pinned, findsOneWidget, reason: why);
              // The hero starts at the window's top, under it.
              expect(tester.getTopLeft(find.byType(NfHero)).dy, 0, reason: why);
              final parts = _parts(tester);
              expect(parts, contains('home-pill'), reason: why);
              final foot = _foot(tester);
              final pill = parts['home-pill']!;
              // The status's line is the one under the pill. That Home loads is on the
              // pull's disc, and has none.
              expect(
                foot,
                says == 'no status' || says == 'loading'
                    ? inInclusiveRange(pill.bottom, pill.bottom + 8)
                    : greaterThan(pill.bottom + 40),
                reason: why,
              );
              for (final offset in const [200.0, 700.0]) {
                await _jump(tester, offset);
                expect(_parts(tester), parts, reason: '$why at $offset');
                expect(_foot(tester), foot, reason: '$why at $offset');
                for (final MapEntry(key: name, value: box) in parts.entries) {
                  expect(box.top, greaterThanOrEqualTo(24), reason: why);
                  expect(box.bottom, lessThanOrEqualTo(foot), reason: why);
                  if (name != 'the wordmark') {
                    expect(
                      findStop(name).hitTestable(),
                      findsOneWidget,
                      reason: '$why: $name at $offset',
                    );
                  }
                }
                // Beside its controls, and at the ground's last line.
                for (final y in [12.0, foot - 1]) {
                  await tester.tapAt(Offset(size.width / 2, y));
                  await tester.pump();
                }
                expect(
                  home.navigator.targets,
                  isEmpty,
                  reason: '$why at $offset',
                );
              }
              expect(tester.takeException(), isNull, reason: why);
            }
          }
        }
      }
    },
  );

  testWidgets(
    "its ground is the page's colour, whole before a word of the hero "
    'gets under it',
    (tester) async {
      for (final (size, scale) in const [
        (Size(320, 568), 1.0),
        (Size(390, 844), 1.0),
        (Size(390, 844), 2.0),
      ]) {
        for (final says in const ['no status', 'a check']) {
          final why = '${size.width.round()} at $scale, $says';
          await _pump(tester, size: size, scale: scale, feed: _statuses[says]);
          final band = tester.widget<PinnedBandSliver>(_pinned);
          expect(
            band.color,
            tester.element(find.byType(HomeScreen)).nf.colors.base,
            reason: why,
          );
          final words = find.descendant(
            of: find.byType(NfHero),
            matching: find.byType(RichText),
          );
          final first = [
            for (final one in words.evaluate())
              tester.getTopLeft(find.byWidget(one.widget)).dy,
          ].reduce((a, b) => a < b ? a : b);
          expect(
            first - _foot(tester),
            greaterThanOrEqualTo(band.fade - precisionErrorTolerance),
            reason: why,
          );
        }
      }
    },
  );

  testWidgets(
    'it stays only where three quarters of the window are left for the '
    'page, a status in it or not',
    (tester) async {
      for (final (preset, size, bar, scale, stays) in const [
        (FormFactorPreset.phonePortrait, Size(320, 568), 24.0, 2.0, true),
        // With its status it would reach 128 down.
        (FormFactorPreset.phonePortrait, Size(360, 512), 24.0, 1.0, true),
        (FormFactorPreset.phonePortrait, Size(360, 500), 24.0, 1.0, false),
      ]) {
        for (final says in const ['no status', 'offline']) {
          final why =
              '${size.width.round()} x ${size.height.round()}, bar $bar, '
              '${(scale * 100).round()} %, $says';
          final home = await _pump(
            tester,
            preset: preset,
            size: size,
            bar: bar,
            scale: scale,
            feed: _statuses[says],
          );
          expect(_pinned, stays ? findsOneWidget : findsNothing, reason: why);
          final parts = _parts(tester);
          await _jump(tester, 250);
          if (stays) {
            expect(_foot(tester), lessThanOrEqualTo(size.height / 4));
            expect(_parts(tester), parts, reason: why);
          } else {
            expect(findStop('home-pill').hitTestable(), findsNothing);
          }
          expect(home.navigator.targets, isEmpty);
          expect(tester.takeException(), isNull, reason: why);
        }
      }
    },
  );

  testWidgets(
    "a phone held sideways keeps the page's pill and the status beside "
    'it wherever the page is, whatever a system bar takes: they cover no more '
    'of the page than themselves',
    (tester) async {
      for (final (size, bar, scale) in const [
        (Size(844, 390), 0.0, 1.0),
        (Size(844, 390), 0.0, 2.0),
        (Size(915, 412), 24.0, 1.0),
        (Size(844, 390), 24.0, 1.0),
        (Size(568, 320), 0.0, 1.0),
        (Size(568, 320), 24.0, 1.0),
      ]) {
        for (final says in const ['no status', 'offline']) {
          final why =
              '${size.width.round()} x ${size.height.round()}, bar $bar, '
              '${(scale * 100).round()} %, $says';
          final home = await _pump(
            tester,
            preset: FormFactorPreset.phoneLandscape,
            size: size,
            bar: bar,
            scale: scale,
            feed: _statuses[says],
          );
          expect(find.byType(NfPagePill), findsOneWidget, reason: why);
          expect(tester.widget<PinnedBandSliver>(_pinned).color, isNull);
          final parts = _parts(tester);
          expect(parts, contains('home-pill'), reason: why);
          expect(parts, contains('home-search'), reason: why);
          // On the narrowest the name takes the room of one, and a pull does the same.
          expect(
            parts.containsKey('home-refresh'),
            size.width > 600,
            reason: why,
          );
          expect(
            parts.containsKey('home-status-retry'),
            says == 'offline',
            reason: why,
          );
          await _jump(tester, 250);
          expect(_parts(tester), parts, reason: why);
          expect(home.navigator.targets, isEmpty);
          expect(tester.takeException(), isNull, reason: why);
        }
      }
    },
  );

  testWidgets('Refresh, the pill and Retry are pressed after a scroll', (
    tester,
  ) async {
    for (final preset in const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
    ]) {
      final home = await _pump(
        tester,
        preset: preset,
        bar: 0,
        feed: _statuses['offline'],
      );
      await _jump(tester, 500);
      home.feed.calls.clear();
      await tester.tap(findStop('home-pill'));
      await tester.pump();
      expect(home.picks, hasLength(1), reason: preset.name);
      await tester.tap(findStop('home-status-retry'));
      await tester.pump();
      if (preset == FormFactorPreset.phoneLandscape) {
        await tester.tap(findStop('home-refresh'));
        await tester.pump();
      }
      expect(home.feed.calls, [
        'retry',
        if (preset == FormFactorPreset.phoneLandscape) 'refresh',
      ], reason: preset.name);
      expect(_page(tester).pixels, 500, reason: preset.name);
    }
  });

  testWidgets('a row that focus or a jump brings in from above comes to rest '
      'under the header, with its status or without', (tester) async {
    for (final preset in const [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.phoneLandscape,
    ]) {
      for (final says in const ['no status', 'offline']) {
        final why = '${preset.name}, $says';
        await _pump(tester, preset: preset, bar: 0, feed: _statuses[says]);
        final foot = _foot(tester);
        final engine = FocusEngine.of(tester.element(find.byType(HomeScreen)));
        final route = FocusMemory.routeKeyOf(
          tester.element(find.byType(HomeScreen)),
        );

        // Focus, from under the header.
        final card = findStop('home-row.1.0');
        await tester.scrollUntilVisible(
          card,
          200,
          scrollable: find.byWidgetPredicate(
            (widget) => widget is Scrollable && widget.axis == Axis.vertical,
          ),
        );
        await tester.pumpAndSettle();
        await _jump(
          tester,
          _page(tester).pixels + tester.getTopLeft(card).dy - foot / 2,
        );
        expect(tester.getTopLeft(card).dy, lessThan(foot), reason: why);
        expect(engine.focusStop(route, 'home-row.1.0'), isTrue, reason: why);
        await tester.pumpAndSettle();
        expectFocus('home-row.1.0');
        expect(
          tester.getTopLeft(card).dy,
          greaterThanOrEqualTo(foot),
          reason: '$why, focused',
        );

        // And the framework's own way.
        await _jump(
          tester,
          _page(tester).pixels + tester.getTopLeft(card).dy - foot / 2,
        );
        await Scrollable.ensureVisible(
          tester.element(card),
          alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtStart,
        );
        await tester.pump();
        expect(
          tester.getTopLeft(card).dy,
          greaterThanOrEqualTo(foot - precisionErrorTolerance),
          reason: '$why, ensureVisible',
        );
      }
    }
  });

  testWidgets("a pull's disc comes out from under the header and its status", (
    tester,
  ) async {
    final home = await _pump(tester, feed: _statuses['offline']);
    final answer = home.feed.holdRefresh();
    final finger = await tester.startGesture(const Offset(195, 422));
    for (var step = 0; step < 12; step++) {
      await finger.moveBy(const Offset(0, 35));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await finger.up();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(
      tester.getRect(find.bySemanticsLabel('Loading…')).top,
      greaterThanOrEqualTo(_foot(tester)),
    );
    answer.complete();
    await tester.pumpAndSettle();
  });

  testWidgets(
    'focus in the header stays on its control as a state gives way to '
    'rows, whose header stays, and back',
    (tester) async {
      final home = await _pump(
        tester,
        feed: HomeFeedShown(
          providerId: alphaBase.id,
          name: alphaBase.name,
          provider: alphaBase,
          phase: HomeFeedPhase.failed,
          failure: FailureReason.offline,
        ),
      );
      expect(_pinned, findsNothing);
      await press(tester, 'D');
      final engine = FocusEngine.of(tester.element(find.byType(HomeScreen)));
      engine.focusStop(
        FocusMemory.routeKeyOf(tester.element(find.byType(HomeScreen))),
        'home-pill',
      );
      await tester.pump();
      expectFocus('home-pill');
      home.feed.emit(rowsFeed());
      await tester.pump();
      await tester.pump();
      expect(_pinned, findsOneWidget);
      expect(focusedStopId(), 'home-pill');
    },
  );

  testWidgets(
    "in a computer's window as narrow as a phone it stays too, as Explore's "
    'does, and a low one has the pill of its own',
    (tester) async {
      const narrow = FormFactorPreset.desktopNarrow;
      await _pump(tester, preset: narrow, bar: 0);
      expect(_pinned, findsOneWidget);
      final top = tester.getTopLeft(findStop('home-pill')).dy;
      await _jump(tester, 200);
      expect(tester.getTopLeft(findStop('home-pill')).dy, top);
      expect(findStop('home-refresh'), findsOneWidget);
      // As a phone's held sideways: a pill of the page's own.
      await _pump(tester, preset: narrow, bar: 0, size: const Size(800, 420));
      expect(find.byType(NfPagePill), findsOneWidget);
    },
  );

  testWidgets("on a tablet and in a computer's larger windows the page's pill stays and the "
      'status goes with the page; on a TV all of it goes', (tester) async {
    for (final (preset, stays) in const [
      (FormFactorPreset.tabletPortrait, true),
      (FormFactorPreset.tabletLandscape, true),
      (FormFactorPreset.desktop, true),
      (FormFactorPreset.tv, false),
    ]) {
      await _pump(tester, preset: preset, bar: 0, feed: _statuses['offline']);
      expect(
        find.byType(NfPagePill),
        stays ? findsOneWidget : findsNothing,
        reason: preset.name,
      );
      final before = _parts(tester);
      expect(before.keys, [
        'home-refresh',
        'home-search',
        'home-pill',
        'home-status-retry',
      ], reason: preset.name);
      await _jump(tester, 60);
      final after = _parts(tester);
      for (final MapEntry(key: name, value: box) in before.entries) {
        expect(
          after[name]!.top,
          moreOrLessEquals(
            stays && name != 'home-status-retry' ? box.top : box.top - 60,
          ),
          reason: '${preset.name}: $name',
        );
      }
    }
  });

  testWidgets(
    'another provider picked on a scrolled page starts at its top, in the '
    'very frame that shows it, and so does None; what is picked already, '
    'Manage Extensions and a dismissal leave the page where it is',
    (tester) async {
      final home = await _pump(tester);
      Future<double> pick(ProviderPick? answer) async {
        await _jump(tester, 700);
        if (answer != null) home.answers.add(answer);
        await tester.tap(findStop('home-pill'));
        await tester.pump();
        return _page(tester).pixels;
      }

      expect(await pick(null), 700);
      expect(await pick(const PickedManage()), 700);
      expect(await pick(const PickedProvider(alphaBase)), 700);

      final beta = readyEntry('Beta');
      expect(await pick(PickedProvider(beta)), 0);
      // Its own rows land on a page that a person may have scrolled by then.
      home.feed.emit(
        rowsFeed(provider: beta, sections: 0, phase: HomeFeedPhase.loading),
      );
      await tester.pump();
      await tester.pump();
      expect(_page(tester).pixels, 0);
      await _jump(tester, 100);
      home.feed.emit(rowsFeed(provider: beta));
      await tester.pump();
      await tester.pump();
      expect(_page(tester).pixels, 100);

      expect(await pick(const PickedNothing()), 0);
      expect(tester.takeException(), isNull);
    },
  );
}
