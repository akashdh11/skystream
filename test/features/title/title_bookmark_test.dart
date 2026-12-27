// Bookmark on the title page, in each of its moments (plan 4B, Task 4B-4): what
// it shows, what it writes and when, and that nothing is loaded twice (carry
// 28).
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart' show NfButton, NfIcons;
import 'package:sky_core/sky_core.dart';
import 'package:sky_extensions/sky_extensions.dart';
import 'package:sky_test/sky_test.dart';
import 'package:sky_data/sky_data.dart' show Bookmark;
import 'package:skystream/common/browse/saved_title_target.dart'
    show SavedTitle, savedTitleTarget;
import 'package:skystream/common/extensions/title_service.dart'
    show LoadedTitle;
import 'package:skystream/features/title/title.dart';

import 'support/bookmark_fakes.dart';
import 'support/page_view_support.dart';
import 'support/sources_fakes.dart';
import 'support/title_fakes.dart';

final _bookmark = findStop('title-bookmark');

NfButton _button(WidgetTester tester) => tester.widget<NfButton>(
  find.ancestor(of: _bookmark, matching: find.byType(NfButton)),
);

bool _isOn(WidgetTester tester) => _button(tester).icon == NfIcons.bookmarked;

Future<void> _press(WidgetTester tester) async {
  await tester.tap(_bookmark);
  await letLand(tester);
}

/// Takes the page away, as Back does.
Future<void> _leave(WidgetTester tester) async {
  final navigator = tester.state<NavigatorState>(find.byType(Navigator));
  navigator.pushReplacement(
    PageRouteBuilder<void>(pageBuilder: (_, _, _) => const SizedBox()),
  );
  await tester.pumpAndSettle();
  expect(find.byType(TitleScreen, skipOffstage: false), findsNothing);
  await letLand(tester);
}

void main() {
  // The film's page is at the address its load gives too: a provider's title is
  // kept under the one, and made from the other.
  final film = skyLoaded();
  final loaded = LoadedTitle(
    film.item.copyWith(url: 'https://site.test/details/dune'),
    film.origin,
  );
  final target = targetOf(film).target as ProviderTitle;

  Future<OpenPage> open(
    WidgetTester tester, {
    bool hasSeed = true,
    FakeBookmarks? bookmarks,
    LoadedTitle? of,
  }) => openTitle(
    tester,
    of ?? film,
    bookmarks: bookmarks,
    seed: hasSeed
        ? seedOf(
            of ?? film,
            posterUrl: 'https://img.test/card.png',
            type: MultimediaContentType.anime,
          )
        : null,
  );

  testWidgets('loaded: it writes what the page has, and loads nothing', (
    tester,
  ) async {
    final page = await open(tester);
    await page.land(loaded);
    expect(_isOn(tester), isFalse);
    // What a screen reader says holds the word that is seen, so that a person
    // who speaks to the device can name it (WCAG 2.5.3).
    void expectHeard({required bool on}) => expect(
      tester.getSemantics(_bookmark),
      isSemantics(
        label: on ? 'Bookmarked' : 'Bookmark',
        hasToggledState: true,
        isToggled: on,
      ),
    );
    expectHeard(on: false);
    await _press(tester);
    expect(_isOn(tester), isTrue);
    expectHeard(on: true);
    expect(page.service.loads, hasLength(1));
    final row = page.bookmarks.rows.value.values.single;
    expect(
      (row.url, row.title, row.posterUrl, row.contentType, row.provider),
      (
        'https://site.test/details/dune',
        'Glass Harbor',
        'https://img.test/card.png',
        'anime',
        skyPlugin.id,
      ),
    );
    expect(row.madeFrom, target.address, reason: 'the cards find it by that');

    await _press(tester);
    expect(_isOn(tester), isFalse);
    expect(page.bookmarks.rows.value, isEmpty);
  });

  testWidgets('it shows what the store has, by the address of the card, or by '
      "the title's own once it has loaded", (tester) async {
    final byCard = await open(
      tester,
      bookmarks: FakeBookmarks([
        bookmarkOf('https://site.test/x', madeFrom: target.address),
      ]),
    );
    expect(_isOn(tester), isTrue);
    // A removal waits for nothing.
    await _press(tester);
    expect(_isOn(tester), isFalse);
    expect(byCard.bookmarks.writes, ['- https://site.test/x']);

    final byKey = await open(
      tester,
      bookmarks: FakeBookmarks([bookmarkOf(loaded.item.url)]),
    );
    expect(_isOn(tester), isFalse);
    await byKey.land(loaded);
    expect(_isOn(tester), isTrue);
    byKey.bookmarks.rows.say(const {});
    await letLand(tester);
    expect(_isOn(tester), isFalse, reason: 'taken out elsewhere');
  });

  // Library showed nothing of it before the site had answered, seconds after the
  // page had said "Bookmarked" (desktop's W13, 29 December).
  testWidgets('pressed while the title loads: it shows and is kept at once, as '
      "its card has it, and gets the title's own key as the page's own load "
      'lands', (tester) async {
    final page = await open(tester);
    await _press(tester);
    expect(_isOn(tester), isTrue);
    final early = page.bookmarks.rows.value.values.single;
    expect(
      (early.url, early.madeFrom, early.title, early.posterUrl),
      (
        target.address,
        target.address,
        'Glass Harbor',
        'https://img.test/card.png',
      ),
    );
    expect((early.contentType, early.provider), ('anime', skyPlugin.id));
    // It opens what the card opened, with nothing loaded.
    expect(savedTitleTarget(SavedTitle.ofBookmark(early)), target);

    await page.land(loaded);
    expect(page.bookmarks.writes, [
      '+ ${target.address}',
      '${target.address} > ${loaded.item.url}',
    ]);
    final row = page.bookmarks.rows.value.values.single;
    expect((row.url, row.madeFrom), (loaded.item.url, target.address));
    expect(page.service.loads, hasLength(1));
    expect(_isOn(tester), isTrue);
  });

  testWidgets(
    'pressed while the title loads, and another page comes over it: it '
    'gets its key all the same',
    (tester) async {
      final page = await open(tester);
      await _press(tester);
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            PageRouteBuilder<void>(pageBuilder: (_, _, _) => const SizedBox()),
          )
          .ignore();
      await tester.pumpAndSettle();
      expect(find.byType(TitleScreen), findsNothing);
      expect(page.bookmarks.rows.value.keys, [target.address]);
      await page.land(loaded);
      expect(page.bookmarks.rows.value.keys, [
        'https://site.test/details/dune',
      ]);
    },
  );

  testWidgets('a second press while the title loads takes it out again, and '
      'nothing comes back as it lands', (tester) async {
    final page = await open(tester);
    await _press(tester);
    await _press(tester);
    expect(_isOn(tester), isFalse);
    expect(page.bookmarks.rows.value, isEmpty);
    await page.land(loaded);
    expect(page.bookmarks.rows.value, isEmpty);
    expect(page.bookmarks.writes, [
      '+ ${target.address}',
      '- ${target.address}',
    ]);
    await _leave(tester);
    expect(page.service.loads, hasLength(1));
  });

  // Before the first is written, before the store has said so, and after it.
  testWidgets(
    'two quick presses leave it as it was, whenever the second comes',
    (tester) async {
      final page = await open(tester);
      final press = _button(tester).onPressed!;
      for (var steps = 0; steps < 24; steps++) {
        press();
        for (var i = 0; i < steps; i++) {
          await Future<void>.microtask(() {});
        }
        press();
        await letLand(tester);
        expect(_isOn(tester), isFalse, reason: '$steps');
        expect(page.bookmarks.rows.value, isEmpty, reason: '$steps');
      }
      await page.land(loaded);
      expect(page.bookmarks.rows.value, isEmpty);
    },
  );

  testWidgets('a second press counts too when the page goes at once', (
    tester,
  ) async {
    final page = await open(tester);
    final press = _button(tester).onPressed!;
    press();
    press();
    await tester.pumpWidget(const SizedBox());
    await letLand(tester);
    expect(page.bookmarks.rows.value, isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the page goes first: the bookmark stays, and nothing is loaded '
      "for it; the title's next page gives it the key", (tester) async {
    final page = await open(tester);
    await _press(tester);
    await _leave(tester);
    expect(page.service.loads, hasLength(1));
    expect(page.bookmarks.rows.value.keys, [target.address]);

    final again = await open(tester, bookmarks: page.bookmarks);
    expect(_isOn(tester), isTrue);
    await again.land(loaded);
    expect(page.bookmarks.rows.value.keys, [loaded.item.url]);
    expect(_isOn(tester), isTrue);
  });

  testWidgets(
    'one title that stands there twice, as after a restore, is one once '
    'its page has loaded, and goes whole when it is taken out',
    (tester) async {
      List<Bookmark> twice() => [
        bookmarkOf(target.address, madeFrom: target.address),
        bookmarkOf(loaded.item.url, madeFrom: target.address),
      ];
      final page = await open(tester, bookmarks: FakeBookmarks(twice()));
      await page.land(loaded);
      expect(page.bookmarks.rows.value.keys, [loaded.item.url]);

      final again = await open(tester, bookmarks: FakeBookmarks(twice()));
      await _press(tester);
      expect(again.bookmarks.rows.value, isEmpty);
      await again.land(loaded);
      expect(again.bookmarks.rows.value, isEmpty);
      expect(_isOn(tester), isFalse);
    },
  );

  testWidgets("v2's bookmark under a card's address stays where it is", (
    tester,
  ) async {
    final page = await open(
      tester,
      bookmarks: FakeBookmarks([bookmarkOf(target.address)]),
    );
    await page.land(loaded);
    expect(page.bookmarks.writes, isEmpty);
  });

  testWidgets('a TMDB title is under its own key from the first press', (
    tester,
  ) async {
    final page = await open(tester, of: tmdbLoaded());
    await _press(tester);
    final key = titleKeyOf(targetOf(tmdbLoaded()).target);
    expect(page.bookmarks.rows.value.keys, [key]);
    await page.land();
    expect(page.bookmarks.rows.value.keys, [key]);
    expect(page.bookmarks.rows.value.values.single.source, kTmdbItemSource);
  });

  testWidgets('a page that has written it leaves nothing to do', (
    tester,
  ) async {
    final page = await open(tester);
    await page.land(loaded);
    await _press(tester);
    await _leave(tester);
    expect(page.service.loads, hasLength(1));
    expect(page.bookmarks.writes, hasLength(1));
  });

  testWidgets('a write that fails takes the mark back, and says so', (
    tester,
  ) async {
    final page = await open(tester);
    await page.land(loaded);
    page.bookmarks.failure = StateError('the disk is full');
    await _press(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_isOn(tester), isFalse);
    expect(find.text("Couldn't add to bookmarks"), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  testWidgets("a bookmark that can't be taken away stays, and that is said", (
    tester,
  ) async {
    final page = await open(
      tester,
      bookmarks: FakeBookmarks([bookmarkOf(loaded.item.url)]),
    );
    await page.land(loaded);
    expect(_isOn(tester), isTrue);
    page.bookmarks.failure = StateError('the disk is full');
    await _press(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(_isOn(tester), isTrue);
    expect(find.text("Couldn't remove it. Try again."), findsOneWidget);
    expect(find.text("Couldn't add to bookmarks"), findsNothing);
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  // It is kept by then, and opens the title another day.
  testWidgets('a load that fails takes nothing back', (tester) async {
    final page = await open(tester);
    await _press(tester);
    page.service.loads.single.fail(
      const ExtensionTimedOut(skyPlugin, Duration(seconds: 90)),
    );
    await letLand(tester);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text("Couldn't add to bookmarks"), findsNothing);
    await _leave(tester);
    expect(page.bookmarks.rows.value.keys, [target.address]);
    expect(page.service.loads, hasLength(1));
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();
  });

  testWidgets('a key that cannot be written leaves the bookmark as it is', (
    tester,
  ) async {
    final page = await open(tester);
    await _press(tester);
    page.bookmarks.failure = StateError('the disk is full');
    await page.land(loaded);
    expect(_isOn(tester), isTrue);
    expect(page.bookmarks.rows.value.keys, [target.address]);
    expect(find.text("Couldn't add to bookmarks"), findsNothing);
  });

  testWidgets('with no card, there is none until the title has loaded', (
    tester,
  ) async {
    final page = await open(tester, hasSeed: false);
    expect(_bookmark, findsNothing);
    await page.land(loaded);
    expect(_isOn(tester), isFalse);
  });

  testWidgets('a store that fails says "not bookmarked", and goes on', (
    tester,
  ) async {
    final page = await open(tester);
    page.bookmarks.rows.fail();
    await page.land(loaded);
    expect(_isOn(tester), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a TMDB title is kept under its key, with no provider', (
    tester,
  ) async {
    final page = await open(tester, of: tmdbLoaded());
    await page.land();
    await _press(tester);
    final row = page.bookmarks.rows.value.values.single;
    final key = titleKeyOf(targetOf(tmdbLoaded()).target);
    expect((row.url, row.madeFrom, row.provider), (key, key, null));
    expect(row.source, kTmdbItemSource);
  });

  // Library opens it by that. The cards write the same (`bookmarkOf`).
  testWidgets("a Stremio title keeps its add-on, and the add-on's own type", (
    tester,
  ) async {
    final target = targetOf(stremioLoaded()).target as StremioTitle;
    final page = await open(tester, of: stremioLoaded());
    await page.land();
    await _press(tester);
    final row = page.bookmarks.rows.value.values.single;
    expect(
      (row.url, row.source, row.addonType, row.addonRef, row.provider),
      (
        titleKeyOf(target),
        kStremioItemSource,
        target.type,
        target.addonRef,
        null,
      ),
    );
  });
}
