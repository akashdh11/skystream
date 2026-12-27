// Home's row "For you" (batch 2, part E): under Continue watching and the synced
// row, over the provider's rows, on every form factor; what a press of its cards
// and of View all opens; and "Not interested" in their menu, with its Undo.
//
// Home is pumped as the shell hosts it, in the state homeScreenOverrides makes,
// its list held at what a case gives (FixedForYou). Every title and address is
// made up.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfArtworkScope,
        NfMenuRow,
        NfPosterCard,
        NfRail,
        NfToastHost,
        PassThroughArtworkUrlResolver;
import 'package:sky_core/sky_core.dart' show ForYouGrid, TmdbKind, TmdbTitle;
import 'package:sky_data/sky_data.dart' show ForYouTitle;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, findStop, focusedStopId, press;
import 'package:skystream/common/extensions/host_checks.dart'
    show hostChecksProvider;
import 'package:skystream/common/for_you/for_you.dart' show forYouProvider;
import 'package:skystream/common/home/continue_watching.dart'
    show ContinueWatchingItem;
import 'package:skystream/common/home/home_choice.dart';
import 'package:skystream/common/home/home_providers.dart';
import 'package:skystream/common/tracking/synced_progress_feed.dart'
    show SyncedProgressState, SyncedShown, SyncedSignedOut;
import 'package:skystream/features/home/application/home_view_state.dart'
    show kHomeRailMaxItems;
import 'package:skystream/features/home/home.dart';
import 'package:skystream/l10n/generated/app_localizations.dart'
    show lookupAppLocalizations;

import '../../common/for_you/support/for_you_fakes.dart'
    show NoBookmarks, suggestion;
import '../../common/home/support/home_fakes.dart';
import '../../support/app_golden.dart';
import '../../support/silent_cache_manager.dart';
import '../developer/support/fakes.dart' show FakeNavigator;
import 'support/home_screen_fakes.dart';

final _three = [
  suggestion(1, name: 'The First'),
  suggestion(2, name: 'The Second', kind: TmdbKind.tv),
  suggestion(3, name: 'The Third'),
];

typedef _Home = ({FakeNavigator navigator, FixedForYou forYou});

Future<_Home> _pump(
  WidgetTester tester, {
  List<ForYouTitle>? forYou,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  HomeChoiceState? choice,
  List<ContinueWatchingItem> continueWatching = const [],
  SyncedProgressState synced = const SyncedSignedOut(),
}) async {
  final navigator = FakeNavigator();
  await pumpAppScreen(
    tester,
    NfArtworkScope(
      resolver: const PassThroughArtworkUrlResolver(),
      cacheManager: SilentCacheManager(),
      child: NfToastHost(
        suppressed: const AlwaysStoppedAnimation<bool>(false),
        child: HomeScreen(openPicker: (_, {required choice}) async => null),
      ),
    ),
    preset: preset,
    overrides: [
      ...homeScreenOverrides(
        choice: choice ?? HomeChosen(alphaBase.id),
        view: const AsyncData(HomeProviders([alphaBase])),
        feed: choice == null ? rowsFeed(sections: 2, items: 6) : null,
        continueWatching: continueWatching,
        synced: synced,
        navigator: navigator,
        bookmarks: NoBookmarks(),
        forYou: forYou ?? _three,
      ),
      hostChecksProvider.overrideWithValue(FakeHostChecks()),
    ],
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(NfToastHost)),
    listen: false,
  );
  return (
    navigator: navigator,
    forYou: container.read(forYouProvider.notifier) as FixedForYou,
  );
}

/// The rails that are built, down the page.
List<String> _rails(WidgetTester tester) {
  final rails = find.byType(NfRail, skipOffstage: false);
  return [
    for (final rail in rails.evaluate())
      (
        id: (rail.widget as NfRail).id,
        top: (rail.renderObject! as RenderBox).localToGlobal(Offset.zero).dy,
      ),
  ].sortedByTop();
}

extension on List<({String id, double top})> {
  List<String> sortedByTop() => (this..sort((a, b) => a.top.compareTo(b.top)))
      .map((it) => it.id)
      .toList();
}

Finder _card(int i) => find.byWidgetPredicate(
  (widget) => widget is NfPosterCard && widget.stopId == 'home-for-you.$i',
  description: 'card home-for-you.$i',
  skipOffstage: false,
);

List<String> _titles(WidgetTester tester) => [
  for (var i = 0; _card(i).evaluate().isNotEmpty; i++)
    tester.widget<NfPosterCard>(_card(i)).title,
];

/// Holds the card [i] down, and picks [action].
Future<void> _pick(WidgetTester tester, int i, String action) async {
  await tester.ensureVisible(_card(i));
  await tester.pumpAndSettle();
  await tester.longPress(_card(i));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(NfMenuRow, action));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('it stands under Continue watching and the synced row, over the '
      "provider's rows, and there is none without a title", (tester) async {
    for (final preset in [
      FormFactorPreset.phonePortrait,
      FormFactorPreset.desktop,
      FormFactorPreset.tv,
    ]) {
      final home = await _pump(
        tester,
        preset: preset,
        continueWatching: [continueItem(at: 1)],
        synced: SyncedShown(
          items: [syncedItem()],
          fetchedAt: DateTime.utc(2026, 11, 26, 10),
        ),
      );
      expect(_rails(tester).take(3), [
        'home-continue',
        'home-synced',
        'home-for-you',
      ], reason: preset.name);
      expect(_titles(tester), ['The First', 'The Second', 'The Third']);
      expect(find.text('For you', skipOffstage: false), findsOneWidget);

      home.forYou.give(const []);
      await tester.pumpAndSettle();
      expect(_rails(tester), isNot(contains('home-for-you')));
      expect(find.text('For you', skipOffstage: false), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('it shows on a Home without a provider too', (tester) async {
    await _pump(tester, choice: const HomeShowsNothing());
    expect(_rails(tester), ['home-for-you']);
  });

  testWidgets(
    'a press opens the title, and View all the page with all of them; '
    'the row itself shows as many as any other',
    (tester) async {
      final home = await _pump(
        tester,
        forYou: [for (var id = 1; id <= 60; id++) suggestion(id)],
        choice: const HomeShowsNothing(),
        preset: FormFactorPreset.desktop,
      );
      final rail = tester.widget<NfRail>(find.byType(NfRail));
      expect((rail.itemCount, rail.maxItems), (60, kHomeRailMaxItems));

      await tester.tap(_card(1));
      await tester.pumpAndSettle();
      expect(home.navigator.targets, [
        const TmdbTitle(TmdbKind.movie, 2, name: 'Film 2'),
      ]);

      await tester.tap(findStop('home-for-you.viewAll'));
      await tester.pumpAndSettle();
      expect(home.navigator.grids, [const ForYouGrid()]);
    },
  );

  testWidgets(
    '"Not interested" takes the card out and says so, and Undo puts it '
    'back',
    (tester) async {
      final home = await _pump(tester, choice: const HomeShowsNothing());
      await tester.longPress(_card(1));
      await tester.pumpAndSettle();
      final rows = [
        for (final row in tester.widgetList<NfMenuRow>(find.byType(NfMenuRow)))
          row.label,
      ];
      expect(rows.last, 'Not interested');
      expect(
        rows,
        hasLength(greaterThan(2)),
        reason: "a poster's own come first",
      );

      await tester.tap(find.widgetWithText(NfMenuRow, 'Not interested'));
      await tester.pumpAndSettle();
      expect(home.forYou.calls, ['not tv/2']);
      expect(_titles(tester), ['The First', 'The Third']);
      expect(find.text('Removed from For you'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(home.forYou.calls, ['not tv/2', 'again tv/2']);
      expect(_titles(tester), ['The First', 'The Second', 'The Third']);
    },
  );

  testWidgets('where the device refuses to keep it, it is out until the app '
      'closes, and Home says that', (tester) async {
    final home = await _pump(tester, choice: const HomeShowsNothing());
    home.forYou.refuse(StateError('no disk'));
    await _pick(tester, 0, 'Not interested');
    expect(_titles(tester), ['The Second', 'The Third']);
    expect(find.text('Removed from For you'), findsNothing);
    final english = lookupAppLocalizations(const Locale('en'));
    expect(find.text(english.settingsNotSaved), findsOneWidget);
  });

  testWidgets('no other row of Home has "Not interested"', (tester) async {
    await _pump(tester);
    final other = find.byWidgetPredicate(
      (widget) => widget is NfPosterCard && widget.stopId == 'home-row.0.0',
      skipOffstage: false,
    );
    await tester.ensureVisible(other);
    await tester.pumpAndSettle();
    await tester.longPress(other);
    await tester.pumpAndSettle();
    expect(find.byType(NfMenuRow), findsWidgets);
    expect(find.text('Not interested'), findsNothing);
  });

  testWidgets(
    'on a TV Down goes through it on the way to the next row, and the '
    'card that takes the place of one that goes has focus, with no button in '
    'the message',
    (tester) async {
      await _pump(
        tester,
        preset: FormFactorPreset.tv,
        continueWatching: [continueItem(at: 1)],
      );
      final met = <String?>[];
      for (var i = 0; i < 9 && focusedStopId() != 'home-continue.0'; i++) {
        await press(tester, 'D');
        await tester.pumpAndSettle();
      }
      for (final key in ['D', 'R', 'D', 'U', 'U', 'D']) {
        await press(tester, key);
        await tester.pumpAndSettle();
        met.add(focusedStopId());
      }
      expect(met, [
        'home-for-you.0',
        'home-for-you.1',
        'home-row.0.0',
        'home-for-you.1',
        'home-continue.0',
        'home-for-you.1',
      ]);

      await press(tester, 'M');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NfMenuRow, 'Not interested'));
      await tester.pumpAndSettle();
      expect(_titles(tester), ['The First', 'The Third']);
      expect(focusedStopId(), 'home-for-you.1');
      expect(find.text('Removed from For you'), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
    },
  );
}
