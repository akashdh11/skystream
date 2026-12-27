// "…" on a title's page (batch 1, drawing e1): it stands beside Bookmark where there
// is something for it, and the party begins with what Play would play.
import 'dart:async' show Completer;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_test/sky_test.dart';
import 'package:skystream/common/browse/left_place.dart';
import 'package:skystream/common/browse/shared_title.dart' show SharedTitle;
import 'package:skystream/common/data/data_providers.dart'
    show collectionStoreProvider;
import 'package:skystream/common/playback/title_party.dart';
import 'package:skystream/common/remote/play_on.dart';

import '../../support/app_golden.dart' show loadAppTestFonts;
import '../library/support/shelf.dart' show Shelf;
import 'support/page_view_support.dart';
import 'support/party_fake.dart';
import 'support/sources_fakes.dart' show skyLoaded, stremioLoaded;
import 'support/watch_fakes.dart' show FakeHistory, rowOf;

final class _Tv implements PlayOn {
  _Tv(this.answer);

  final Completer<PlayOnResult> answer;
  final sent = <SharedTitle>[];
  final lefts = <LeftPlace?>[];
  int opened = 0;

  @override
  String get deviceName => 'Living room TV';

  @override
  Future<PlayOnResult> play(SharedTitle title, {LeftPlace? left}) {
    sent.add(title);
    lefts.add(left);
    return answer.future;
  }

  @override
  void openRemote() => opened++;
}

final _menu = findStop('title-menu');
final _connecting = find.text('Connecting to Living room TV…');
const _hour = Duration(hours: 1);

/// A sheet comes up from the foot of the window, and goes back there.
Future<void> _settles(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The same, once the database has answered: its answers come outside the test's clock.
Future<void> _stores(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(pumpEventQueue);
    await _settles(tester);
  }
}

void main() {
  setUpAll(loadAppTestFonts);

  testWidgets('without a party and a TV it still has the collections', (
    tester,
  ) async {
    final page = await openTitle(tester, skyLoaded());
    await page.land();
    await tester.tap(_menu);
    await _settles(tester);
    expect(find.text('Add to a collection'), findsOneWidget);
    expect(find.text('Start a watch party'), findsNothing);
    expect(find.textContaining('Play on'), findsNothing);
  });

  testWidgets('into a collection: its tick bookmarks the title too', (
    tester,
  ) async {
    final shelf = Shelf();
    final weekend = await shelf.collections.make('Weekend');
    final page = await openTitle(
      tester,
      skyLoaded(),
      more: [collectionStoreProvider.overrideWithValue(shelf.collections)],
    );
    await page.land();
    expect(page.bookmarks.rows.value, isEmpty);
    await tester.tap(_menu);
    await _settles(tester);
    await tester.tap(find.text('Add to a collection'));
    await _stores(tester);
    await tester.tap(find.text('Weekend'));
    await _stores(tester);
    final kept = page.bookmarks.rows.value.values.single;
    expect(kept.title, skyLoaded().item.title);
    final having = await tester.runAsync(
      () => shelf.collections.having(kept.url),
    );
    expect(having, {weekend});
  });

  for (final preset in [
    FormFactorPreset.phonePortrait,
    FormFactorPreset.phoneLandscape,
    FormFactorPreset.tabletPortrait,
    FormFactorPreset.desktop,
  ]) {
    testWidgets('it stands beside Bookmark: ${preset.name}', (tester) async {
      final party = FakeParty();
      final page = await openTitle(
        tester,
        skyLoaded(),
        preset: preset,
        more: [titlePartyProvider.overrideWithValue(party)],
      );
      await page.land();
      final mark = tester.getRect(findStop('title-bookmark'));
      final menu = tester.getRect(_menu);
      expect(menu.center.dy, closeTo(mark.center.dy, 1));
      expect(menu.left, greaterThan(mark.right));
      expect(menu.left - mark.right, lessThan(20));
      expect(menu.height, mark.height);
      await tester.tap(_menu);
      await _settles(tester);
      await tester.tap(find.text('Start a watch party'));
      await _settles(tester);
      final (:title, :launch) = party.opened.single;
      expect(title!.isFilm, isTrue);
      expect(title.name, skyLoaded().item.title);
      expect(launch, isNotNull, reason: "a provider's title opens by itself");
    });
  }

  testWidgets('the one that runs is opened, not begun', (tester) async {
    final party = FakeParty()..isOn = true;
    final page = await openTitle(
      tester,
      skyLoaded(),
      more: [titlePartyProvider.overrideWithValue(party)],
    );
    await page.land();
    await tester.tap(_menu);
    await _settles(tester);
    expect(find.text('Start a watch party'), findsNothing);
    await tester.tap(find.text('Watch party'));
    await _settles(tester);
    expect(party.opened, hasLength(1));
  });

  for (final (result, text) in [
    (PlayOnResult.sent, 'Sent to Living room TV'),
    (PlayOnResult.notReached, startsWith("Living room TV doesn't answer.")),
    (PlayOnResult.refused, "Living room TV couldn't open this title."),
  ]) {
    testWidgets('to the TV that the phone steers: ${result.name}', (
      tester,
    ) async {
      final tv = _Tv(Completer());
      final page = await openTitle(
        tester,
        skyLoaded(),
        more: [playOnProvider.overrideWithValue(tv)],
      );
      await page.land();
      await tester.tap(_menu);
      await _settles(tester);
      expect(find.text('Start a watch party'), findsNothing);
      await tester.tap(find.text('Play on Living room TV'));
      await _settles(tester);
      expect(find.text('Play on Living room TV'), findsNothing);
      expect(tv.sent.single.name, skyLoaded().item.title);
      Finder said() => find.byWidgetPredicate(
        (it) => it is Text && wrapMatcher(text).matches(it.data, {}),
      );
      expect(said(), findsNothing, reason: 'it has not answered yet');
      // For as long as that takes.
      expect(_connecting, findsOneWidget);
      await tester.pump(const Duration(seconds: 12));
      expect(_connecting, findsOneWidget);
      tv.answer.complete(result);
      await _settles(tester);
      expect(said(), findsOneWidget);
      expect(_connecting, findsNothing);
      // The way to Pause, where there is something to pause.
      final remote = find.text('Phone remote');
      if (result == PlayOnResult.sent) {
        await tester.pump(const Duration(seconds: 5));
        await tester.tap(remote);
        await _settles(tester);
        expect(tv.opened, 1);
      } else {
        expect(remote, findsNothing);
      }
      // Until it goes.
      await tester.pump(const Duration(seconds: 15));
      await _settles(tester);
      expect(said(), findsNothing);
    });
  }

  testWidgets('a TV that answers at once: one message, not two', (
    tester,
  ) async {
    final tv = _Tv(Completer()..complete(PlayOnResult.sent));
    final page = await openTitle(
      tester,
      skyLoaded(),
      more: [playOnProvider.overrideWithValue(tv)],
    );
    await page.land();
    await tester.tap(_menu);
    await _settles(tester);
    await tester.tap(find.text('Play on Living room TV'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      expect(_connecting, findsNothing);
    }
    expect(find.text('Sent to Living room TV'), findsOneWidget);
  });

  for (final (what, at, left) in [
    ('begun: where Resume goes on', 0.4, (place: _hour * 0.4, atMs: 7000)),
    ('seen to its end: from the start', 0.99, null),
    ('hardly begun: from the start', 0.0, null),
  ]) {
    testWidgets('the TV hears where it was left here, $what', (tester) async {
      final tv = _Tv(Completer());
      final loaded = skyLoaded();
      final page = await openTitle(
        tester,
        loaded,
        history: FakeHistory(
          row: rowOf(loaded.item.url, null, at: at, time: 7000),
        ),
        more: [playOnProvider.overrideWithValue(tv)],
      );
      await page.land();
      await tester.tap(_menu);
      await _settles(tester);
      await tester.tap(find.text('Play on Living room TV'));
      await _settles(tester);
      expect(tv.lefts, [left]);
    });
  }

  testWidgets('its remote is in the menu too', (tester) async {
    final tv = _Tv(Completer());
    final page = await openTitle(
      tester,
      skyLoaded(),
      more: [playOnProvider.overrideWithValue(tv)],
    );
    await page.land();
    await tester.tap(_menu);
    await _settles(tester);
    final remote = find.text('Phone remote');
    expect(
      tester.getCenter(find.text('Play on Living room TV')).dy,
      lessThan(tester.getCenter(remote).dy),
    );
    await tester.tap(remote);
    await _settles(tester);
    expect(tv.opened, 1);
    expect(tv.sent, isEmpty);
  });

  testWidgets('with a TV and a party both are there', (tester) async {
    final page = await openTitle(
      tester,
      skyLoaded(),
      more: [
        titlePartyProvider.overrideWithValue(FakeParty()),
        playOnProvider.overrideWithValue(_Tv(Completer())),
      ],
    );
    await page.land();
    await tester.tap(_menu);
    await _settles(tester);
    expect(
      tester.getCenter(find.text('Play on Living room TV')).dy,
      lessThan(tester.getCenter(find.text('Start a watch party')).dy),
    );
  });

  testWidgets('a channel only goes into a collection', (tester) async {
    final page = await openTitle(
      tester,
      skyLoaded(type: MultimediaContentType.livestream),
      more: [
        titlePartyProvider.overrideWithValue(FakeParty()),
        playOnProvider.overrideWithValue(_Tv(Completer())),
      ],
    );
    await page.land();
    await tester.tap(_menu);
    await _settles(tester);
    expect(find.text('Add to a collection'), findsOneWidget);
    expect(find.text('Start a watch party'), findsNothing);
    expect(find.textContaining('Play on'), findsNothing);
    expect(find.text('Phone remote'), findsNothing);
  });

  testWidgets('a TV: right of Bookmark, and Back comes back to it', (
    tester,
  ) async {
    final page = await openTitle(
      tester,
      skyLoaded(),
      preset: FormFactorPreset.tv,
      more: [titlePartyProvider.overrideWithValue(FakeParty())],
    );
    await page.land();
    expectFocus('title-play');
    await press(tester, 'RR');
    expectFocus('title-menu');
    await press(tester, 'O');
    await _settles(tester);
    expect(find.text('Start a watch party'), findsOneWidget);
    await press(tester, 'B');
    await _settles(tester);
    expectFocus('title-menu');
  });

  testWidgets('large text on a phone keeps both on one line', (tester) async {
    final page = await openTitle(
      tester,
      skyLoaded(),
      textScale: 2,
      more: [titlePartyProvider.overrideWithValue(FakeParty())],
    );
    await page.land();
    expect(tester.takeException(), isNull);
    expect(
      tester.getCenter(_menu).dy,
      closeTo(tester.getCenter(findStop('title-bookmark')).dy, 1),
    );
  });

  testWidgets('with neither Play nor a search it stands beside Bookmark', (
    tester,
  ) async {
    final loaded = stremioLoaded();
    final page = await openTitle(
      tester,
      loaded,
      seed: seedOf(loaded),
      decision: const SafeStartDecision(skipExtensions: true, failedStarts: 2),
      more: [titlePartyProvider.overrideWithValue(FakeParty())],
    );
    await page.land();
    await tester.pumpAndSettle();
    expect(findStop('title-play'), findsNothing);
    expect(findStop('title-find-streams'), findsNothing);
    final mark = tester.getRect(findStop('title-bookmark'));
    final menu = tester.getRect(_menu);
    expect(menu.center.dy, closeTo(mark.center.dy, 1));
    expect(menu.left, greaterThan(mark.right));
  });
}
