// Batch 1, part 12: the person's collections in Library, on the app's own router
// and shell, over a real store in memory: the row over the bookmarks, a
// collection's page, its order by hand and by keys, and the sheet that sorts a
// title in.
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart' show CustomSemanticsAction;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show NfIcons, NfMenuRow, NfPosterCard, NfWideCard;
import 'package:sky_core/sky_core.dart' show AppDestination, LibraryTab;
import 'package:sky_data/sky_data.dart' show TitleCollection;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, expectFocus, findStop, press;
import 'package:skystream/common/browse/collection_parts.dart';
import 'package:skystream/common/browse/collection_sheet.dart';
import 'package:skystream/common/l10n/own_direction.dart';
import 'package:skystream/common/navigation/app_navigator_provider.dart';
import 'package:skystream/features/library/presentation/collection_page.dart';
import 'package:skystream/features/library/presentation/library_screen.dart';

import 'support/library_harness.dart';
import 'support/shelf.dart';

const _tv = FormFactorPreset.tv;

/// Library's Bookmarks with [films] films, of which those at the places [mine] are
/// in the collection `Weekend`, in that order.
Future<(LibraryHarness, Shelf, String)> _pump(
  WidgetTester tester, {
  int films = 5,
  List<int> mine = const [0, 1, 2],
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection textDirection = TextDirection.ltr,
}) async {
  final shelf = Shelf();
  await shelf.fill(films);
  final id = await shelf.collections.make('Weekend');
  for (final place in mine) {
    await shelf.collections.put(filmAt(place).url, into: {id});
  }
  final library = await _open(
    tester,
    shelf,
    preset: preset,
    textDirection: textDirection,
  );
  return (library, shelf, id);
}

Future<LibraryHarness> _open(
  WidgetTester tester,
  Shelf shelf, {
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  TextDirection textDirection = TextDirection.ltr,
}) async {
  final library = await pumpLibrary(
    tester,
    preset: preset,
    textDirection: textDirection,
    counts: countsOf(downloads: 0),
    shelf: shelf,
  );
  await settleShelf(tester);
  await library.choose(LibraryTab.bookmarks);
  await settleShelf(tester);
  return library;
}

/// [_pump], with the page of `Weekend` open.
Future<(LibraryHarness, Shelf, String)> _pumpPage(
  WidgetTester tester, {
  List<int> mine = const [0, 1, 2],
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
}) async {
  final (library, shelf, id) = await _pump(tester, mine: mine, preset: preset);
  await tester.tap(find.text('Weekend'));
  await settleShelf(tester);
  expect(find.byType(CollectionPage), findsOneWidget);
  return (library, shelf, id);
}

/// What the store has in the collection [id], asked on the real event loop.
Future<List<String>> _titlesOf(
  WidgetTester tester,
  Shelf shelf,
  String id,
) async => [
  for (final row in (await tester.runAsync(
    () => shelf.collections.watchTitles(id).first,
  ))!)
    row.bookmark.title,
];

Future<List<TitleCollection>> _all(WidgetTester tester, Shelf shelf) async =>
    (await tester.runAsync(() => shelf.collections.watchAll().first))!;

/// The titles of the cards on the page of a collection.
List<String> _cards(WidgetTester tester) => [
  for (final card in tester.widgetList<NfPosterCard>(
    find.descendant(
      of: find.byType(CollectionPage),
      matching: find.byType(NfPosterCard),
    ),
  ))
    card.title,
];

/// The names of the rows on show, top down.
List<String> _rows(WidgetTester tester) => [
  for (final row in tester.widgetList<CollectionRow>(
    find.byType(CollectionRow),
  ))
    row.name,
];

/// Whether the row called [name] is ticked.
bool? _ticked(WidgetTester tester, String name) => tester
    .widgetList<CollectionRow>(find.byType(CollectionRow))
    .firstWhere((row) => row.name == name)
    .check;

Finder _menuRow(String label) => find.widgetWithText(NfMenuRow, label);

Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.tap(what);
  await settleShelf(tester);
}

/// Opens the menu of the card called [title]. It is brought to the middle first: a
/// phone's bar may lie over it.
Future<void> _hold(WidgetTester tester, String title) async {
  final card = find.text(title);
  await Scrollable.ensureVisible(tester.element(card), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.longPress(card);
  await tester.pumpAndSettle();
}

/// Opens the menu of the page on show and picks [label].
Future<void> _pick(WidgetTester tester, String label) async {
  await _tap(tester, findStop('collection-more'));
  await _tap(tester, _menuRow(label));
}

void main() {
  group('the row over the bookmarks', () {
    testWidgets('with no collection there is a small button alone, which makes '
        'the first one and opens it', (tester) async {
      final shelf = Shelf();
      await shelf.fill(3);
      final library = await _open(tester, shelf);
      expect(find.text('Collections'), findsNothing);
      expect(find.text('All bookmarks'), findsOneWidget);
      await _tap(tester, find.text('New collection'));
      await tester.enterText(find.byType(EditableText), '  Weekend ');
      await _tap(tester, find.text('Save'));
      expect((await _all(tester, shelf)).single.name, 'Weekend');
      expect(find.byType(CollectionPage), findsOneWidget);
      expect(find.text('No titles yet'), findsWidgets);
      await library.back();
      expect(find.byType(CollectionPage), findsNothing);
      expect(find.text('Collections'), findsOneWidget);
    });

    testWidgets(
      'has a card for each, with its name and count, and the one that '
      'makes a new one behind them',
      (tester) async {
        await _pump(tester);
        final cards = tester
            .widgetList<NfWideCard>(find.byType(NfWideCard))
            .toList();
        expect(
          [for (final card in cards) (card.title, card.subtitle)],
          [('Weekend', '3 titles'), ('New collection', null)],
        );
        expect(
          tester.getTopLeft(find.text('Collections')).dy,
          lessThan(tester.getTopLeft(find.text('All bookmarks')).dy),
        );
      },
    );

    testWidgets('a name of more than 50 characters, or none, is not taken', (
      tester,
    ) async {
      final (_, shelf, _) = await _pump(tester);
      await _tap(tester, find.text('New collection'));
      for (final name in ['   ', 'x' * 51]) {
        await tester.enterText(find.byType(EditableText), name);
        await _tap(tester, find.text('Save'));
        expect(
          find.text('Give it a name of up to 50 characters.'),
          findsOneWidget,
        );
      }
      await _tap(tester, find.text('Cancel'));
      expect(await _all(tester, shelf), hasLength(1));
    });

    testWidgets('its menu names one anew, and deletes it after a question: the '
        'titles stay bookmarked', (tester) async {
      final (_, shelf, _) = await _pump(tester);
      await tester.longPress(find.text('Weekend'));
      await tester.pumpAndSettle();
      await _tap(tester, _menuRow('Rename'));
      await tester.enterText(find.byType(EditableText), 'With Maya');
      await _tap(tester, find.text('Save'));
      expect(find.text('With Maya'), findsOneWidget);

      await tester.longPress(find.text('With Maya'));
      await tester.pumpAndSettle();
      await _tap(tester, _menuRow('Delete'));
      expect(find.text('Delete “With Maya”?'), findsOneWidget);
      await _tap(tester, find.text('Delete'));
      expect(await _all(tester, shelf), isEmpty);
      expect(find.text('Collections'), findsNothing);
      expect(find.byType(NfPosterCard), findsNWidgets(5));
    });

    testWidgets('stays when the last bookmark goes, over the word on how one '
        'comes', (tester) async {
      final (_, shelf, _) = await _pump(tester, films: 1, mine: [0]);
      await shelf.bookmarks.removeTitle(filmAt(0));
      await settleShelf(tester);
      expect(find.text('No titles yet'), findsOneWidget);
      expect(find.textContaining('Bookmark a title'), findsOneWidget);
    });

    testWidgets('on a TV: Down goes into the row, along it to the new one, and '
        'on to the bookmarks', (tester) async {
      await _pump(tester, preset: _tv);
      expectFocus('library-collections.0');
      await press(tester, 'R');
      expectFocus('library-collections.1');
      await press(tester, 'D');
      await tester.pumpAndSettle();
      expectFocus('library-bookmarks.0');
      await press(tester, 'U');
      expectFocus('library-collections.1');
      await press(tester, 'U');
      expectFocus(tabStop(LibraryTab.bookmarks));
    });

    testWidgets('on a TV with none, the button lies between the tabs and the '
        'bookmarks', (tester) async {
      final shelf = Shelf();
      await shelf.fill(3);
      await _open(tester, shelf, preset: _tv);
      expectFocus('library-bookmarks.0');
      await press(tester, 'U');
      expectFocus('library-collections-new');
      await press(tester, 'U');
      expectFocus(tabStop(LibraryTab.bookmarks));
    });

    testWidgets('collections that cannot be read keep nobody from the '
        'bookmarks', (tester) async {
      final shelf = Shelf();
      await shelf.fill(3);
      shelf.breakCollections();
      await _open(tester, shelf);
      expect(find.byType(NfPosterCard), findsNWidgets(3));
    });
  });

  group("a collection's page", () {
    testWidgets('has its titles in their order, and its menu takes one out, '
        'which Undo brings back to its place', (tester) async {
      final (_, shelf, id) = await _pumpPage(tester, mine: [2, 0, 1]);
      expect(_cards(tester), ['Film 2', 'Film 0', 'Film 1']);
      await tester.longPress(find.text('Film 0').last);
      await tester.pumpAndSettle();
      await _tap(tester, _menuRow('Remove from this collection'));
      expect(_cards(tester), ['Film 2', 'Film 1']);
      expect(find.text('Removed from Weekend'), findsOneWidget);
      await _tap(tester, find.text('Undo'));
      expect(_cards(tester), ['Film 2', 'Film 0', 'Film 1']);
      expect(await _titlesOf(tester, shelf, id), [
        'Film 2',
        'Film 0',
        'Film 1',
      ]);
    });

    testWidgets('two that were taken out one after the other are back in their '
        'places, whichever Undo comes first', (tester) async {
      final (_, shelf, id) = await _pumpPage(tester);
      for (final name in ['Film 0', 'Film 1']) {
        await tester.longPress(find.text(name).last);
        await tester.pumpAndSettle();
        await _tap(tester, _menuRow('Remove from this collection'));
      }
      expect(_cards(tester), ['Film 2']);
      // The messages come one after the other: the first one's is still there.
      await _tap(tester, find.text('Undo'));
      expect(_cards(tester), ['Film 0', 'Film 2']);
      await _tap(tester, find.text('Undo'));
      expect(await _titlesOf(tester, shelf, id), [
        'Film 0',
        'Film 1',
        'Film 2',
      ]);
    });

    testWidgets(
      'a name in letters that go the other way keeps its direction in '
      'the heading, the question and the message',
      (tester) async {
        const name = 'סוף שבוע+';
        final kept = keptInOwnDirection(name, page: TextDirection.ltr);
        expect(kept, isNot(name));
        final (library, shelf, _) = await _pump(tester, mine: [0]);
        final id = await shelf.collections.make(name);
        await shelf.collections.put(filmAt(1).url, into: {id});
        await settleShelf(tester);
        await _tap(tester, find.text(name));
        expect(find.text(kept), findsWidgets);
        await tester.longPress(find.text('Film 1').last);
        await tester.pumpAndSettle();
        await _tap(tester, _menuRow('Remove from this collection'));
        expect(find.text('Removed from $kept'), findsOneWidget);
        await _pick(tester, 'Delete');
        expect(find.text('Delete “$kept”?'), findsOneWidget);
        expect(library.app.location, startsWith('/library/collection'));
      },
    );

    testWidgets('a bookmark taken away there goes out of it, and Undo brings '
        'both back', (tester) async {
      await _pumpPage(tester);
      await tester.longPress(find.text('Film 1').last);
      await tester.pumpAndSettle();
      await _tap(tester, _menuRow('Remove from bookmarks'));
      expect(_cards(tester), ['Film 0', 'Film 2']);
      await _tap(tester, find.text('Undo'));
      expect(_cards(tester), ['Film 0', 'Film 1', 'Film 2']);
    });

    testWidgets('closes when its collection is deleted, here or elsewhere, and '
        'only once', (tester) async {
      final (library, shelf, id) = await _pumpPage(tester);
      await _pick(tester, 'Delete');
      await _tap(tester, find.text('Delete'));
      expect(library.app.location, '/library');
      expect(find.byType(LibraryScreen), findsOneWidget);

      final other = await shelf.collections.make('Other');
      await settleShelf(tester);
      expect(other, isNot(id));
      await _tap(tester, find.text('Other'));
      // A title's page lies over it as another device deletes it.
      await library.openTitle();
      await shelf.collections.remove(other);
      await settleShelf(tester);
      expect(library.app.location, startsWith('/title'));
      await library.back();
      await settleShelf(tester);
      expect(library.app.location, '/library');
    });

    testWidgets('opens over the Library that lies over a title too, and Back '
        'gives back one after the other', (tester) async {
      final (library, _, id) = await _pumpPage(tester);
      await library.back();
      await library.openTitle();
      final title = library.app.location;
      library.container
          .read(appNavigatorProvider)
          .openLibrary(LibraryTab.bookmarks);
      await settleShelf(tester);
      final over = library.app.location;
      expect(over, isNot('/library'));
      await _tap(tester, find.text('Weekend'));
      expect(library.app.location, '$over/collection/$id');
      expect(_cards(tester), hasLength(3));
      await library.back();
      expect(library.app.location, over);
      await library.back();
      expect(library.app.location, title);
      await library.back();
      expect(library.app.location, '/library');
    });

    testWidgets('comes back as it was from another tab', (tester) async {
      final (library, _, id) = await _pumpPage(tester);
      await library.goTab(AppDestination.settings);
      await library.goTab(AppDestination.library);
      expect(library.app.location, '/library/collection/$id');
      expect(_cards(tester), hasLength(3));
    });

    testWidgets(
      'has its name for a screen reader, and one that is not there is '
      'left at once',
      (tester) async {
        final (library, _, _) = await _pumpPage(tester);
        expect(find.bySemanticsLabel('Weekend'), findsWidgets);
        await library.back();
        library.container
            .read(appNavigatorProvider)
            .openCollection('nobody')
            .ignore();
        await settleShelf(tester);
        expect(library.app.location, '/library');
      },
    );
  });

  group('the order', () {
    testWidgets('by hand: a title is dragged by its handle, and the store has '
        'it', (tester) async {
      final (_, shelf, id) = await _pumpPage(tester);
      await _pick(tester, 'Change order');
      expect(_rows(tester), ['Film 0', 'Film 1', 'Film 2']);
      expect(find.text('1 of 3'), findsOneWidget);
      final handle = find.byIcon(NfIcons.dragHandle).first;
      final extent = tester.getSize(find.byType(CollectionRow).first).height;
      Future<void> drag(
        Offset from, {
        required int rows,
        Duration? held,
      }) async {
        final finger = await tester.startGesture(from);
        if (held != null) await tester.pump(held);
        for (var step = 0; step < 5; step++) {
          await finger.moveBy(Offset(0, rows * extent / 5));
          await tester.pump(const Duration(milliseconds: 50));
        }
        await finger.up();
        await settleShelf(tester);
      }

      await drag(tester.getCenter(handle), rows: 2);
      expect(_rows(tester), ['Film 1', 'Film 2', 'Film 0']);
      // Or by itself, after a long press.
      await drag(
        tester.getCenter(find.text('Film 0')),
        rows: -1,
        held: const Duration(seconds: 1),
      );
      expect(_rows(tester), ['Film 1', 'Film 0', 'Film 2']);
      // A click picks nothing up.
      await tester.tap(find.text('Film 1'), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
      expect(find.byIcon(NfIcons.sort), findsNothing);
      await _tap(tester, find.text('Done'));
      expect(_cards(tester), ['Film 1', 'Film 0', 'Film 2']);
      expect(await _titlesOf(tester, shelf, id), _cards(tester));
    });

    testWidgets('on a TV: OK picks a title up, it goes with the arrows and '
        'stays in the list, OK puts it down', (tester) async {
      final (library, shelf, id) = await _pumpPageOnTv(tester);
      await press(tester, 'O');
      expectFocus('collection-order.0');
      await press(tester, 'U');
      expectFocus('collection-order.0');
      await press(tester, 'D');
      expect(_rows(tester), ['Film 1', 'Film 0', 'Film 2']);
      expectFocus('collection-order.1');
      // Nothing is written until it is put down.
      expect(await _titlesOf(tester, shelf, id), [
        'Film 0',
        'Film 1',
        'Film 2',
      ]);
      await press(tester, 'D');
      await press(tester, 'D');
      expectFocus('collection-order.2');
      await press(tester, 'O');
      await settleShelf(tester);
      expect(await _titlesOf(tester, shelf, id), [
        'Film 1',
        'Film 2',
        'Film 0',
      ]);
      // It is down: the arrows walk again.
      await press(tester, 'U');
      expect(_rows(tester), ['Film 1', 'Film 2', 'Film 0']);

      // Back puts one down first, then ends it, then leaves the page.
      await press(tester, 'O');
      await press(tester, 'U');
      await library.back();
      await settleShelf(tester);
      expect(await _titlesOf(tester, shelf, id), [
        'Film 2',
        'Film 1',
        'Film 0',
      ]);
      expect(find.text('Change order'), findsOneWidget);
      await library.back();
      expect(find.text('Change order'), findsNothing);
      expect(_cards(tester), ['Film 2', 'Film 1', 'Film 0']);
      await library.back();
      expect(library.app.location, '/library');
    });

    testWidgets('a screen reader has an action for each move', (tester) async {
      final (_, shelf, id) = await _pumpPage(tester);
      await _pick(tester, 'Change order');
      // On the row itself, which has a name, and not on a box around it.
      final row = find.semantics.byLabel(RegExp('^Film 0, '));
      expect(row, findsOne);
      tester.semantics.customAction(
        row,
        const CustomSemanticsAction(label: 'Move down'),
      );
      await settleShelf(tester);
      const order = ['Film 1', 'Film 0', 'Film 2'];
      expect(await _titlesOf(tester, shelf, id), order);
      expect(_rows(tester), order);
    });

    testWidgets(
      'a title that comes while one is dragged waits, and the dragged '
      'one is moved, no other',
      (tester) async {
        final (_, shelf, id) = await _pumpPage(tester);
        await _pick(tester, 'Change order');
        final extent = tester.getSize(find.byType(CollectionRow).first).height;
        final finger = await tester.startGesture(
          tester.getCenter(find.byIcon(NfIcons.dragHandle).first),
        );
        for (var step = 0; step < 5; step++) {
          await finger.moveBy(Offset(0, extent / 5));
          await tester.pump(const Duration(milliseconds: 50));
        }
        await finger.up();
        await tester.pump();
        // It is let go and on its way down. Another device's title comes first.
        await writeBeside(tester, () async {
          await shelf.collections.put(filmAt(4).url, into: {id});
          await shelf.collections.move(
            id,
            filmAt(4).url,
            before: filmAt(0).url,
          );
        });
        await settleShelf(tester);
        const order = ['Film 4', 'Film 1', 'Film 0', 'Film 2'];
        expect(await _titlesOf(tester, shelf, id), order);
        expect(_rows(tester), order);
      },
    );

    testWidgets(
      'a title that comes while one is picked up shows once that lies '
      'where it was',
      (tester) async {
        final (_, shelf, id) = await _pumpPageOnTv(tester);
        await press(tester, 'O');
        await writeBeside(
          tester,
          () => shelf.collections.put(filmAt(4).url, into: {id}),
        );
        await settleShelf(tester);
        expect(_rows(tester), ['Film 0', 'Film 1', 'Film 2']);
        await press(tester, 'O');
        await settleShelf(tester);
        expect(_rows(tester), ['Film 0', 'Film 1', 'Film 2', 'Film 4']);
      },
    );

    testWidgets('that the store refuses is as it was, and says so', (
      tester,
    ) async {
      final (_, shelf, id) = await _pumpPageOnTv(tester);
      shelf.refuseChanges('collection_titles');
      await press(tester, 'ODO');
      await settleShelf(tester);
      expect(find.text("Couldn't save this."), findsOneWidget);
      expect(_rows(tester), ['Film 0', 'Film 1', 'Film 2']);
      expect(await _titlesOf(tester, shelf, id), _rows(tester));
    });
  });

  group('the sheet', () {
    testWidgets("from a bookmark's menu: each tick is written at once, and a "
        'new collection has the title', (tester) async {
      final (_, shelf, id) = await _pump(tester);
      await _hold(tester, 'Film 4');
      await _tap(tester, _menuRow('Add to a collection'));
      expect(_rows(tester), ['Weekend', 'New collection']);
      expect(_ticked(tester, 'Weekend'), isFalse);
      await _tap(tester, find.widgetWithText(CollectionRow, 'Weekend'));
      expect(_ticked(tester, 'Weekend'), isTrue);
      expect(await _titlesOf(tester, shelf, id), hasLength(4));
      await _tap(tester, find.widgetWithText(CollectionRow, 'Weekend'));
      expect(_ticked(tester, 'Weekend'), isFalse);
      expect(await _titlesOf(tester, shelf, id), hasLength(3));

      await _tap(tester, find.widgetWithText(CollectionRow, 'New collection'));
      await tester.enterText(find.byType(EditableText), 'With Maya');
      await _tap(tester, find.text('Save'));
      expect(_ticked(tester, 'With Maya'), isTrue);
      await _tap(tester, find.text('Done'));
      expect(find.byType(CollectionRow), findsNothing);
      final maya = (await _all(tester, shelf)).last;
      expect((maya.name, maya.count), ('With Maya', 1));
    });

    testWidgets('for a title that is no bookmark yet: the first tick makes it '
        'one, and taking the tick away leaves it', (tester) async {
      final (_, shelf, id) = await _pump(tester);
      final context = tester.element(find.byType(LibraryScreen));
      showAddToCollection(context, filmAt(70)).ignore();
      await settleShelf(tester);
      expect(await shelf.has(tester, filmAt(70)), isFalse);
      for (final count in [4, 3]) {
        await _tap(tester, find.widgetWithText(CollectionRow, 'Weekend'));
        expect(await shelf.has(tester, filmAt(70)), isTrue);
        expect(await _titlesOf(tester, shelf, id), hasLength(count));
      }
    });

    testWidgets(
      'a bookmark that was taken away comes back with its collections, '
      'and the sheet says so',
      (tester) async {
        final (_, shelf, id) = await _pump(tester);
        final later = await shelf.collections.make('Later');
        await tester.runAsync(() => shelf.bookmarks.remove(filmAt(1).url));
        await settleShelf(tester);
        showAddToCollection(
          tester.element(find.byType(LibraryScreen)),
          filmAt(1),
        ).ignore();
        await settleShelf(tester);
        expect(_ticked(tester, 'Weekend'), isFalse);
        await _tap(tester, find.widgetWithText(CollectionRow, 'Later'));
        expect(_ticked(tester, 'Later'), isTrue);
        expect(_ticked(tester, 'Weekend'), isTrue);
        expect(await _titlesOf(tester, shelf, id), [
          'Film 0',
          'Film 1',
          'Film 2',
        ]);
        expect(await _titlesOf(tester, shelf, later), ['Film 1']);
      },
    );

    testWidgets('a new collection that cannot take the title is not made', (
      tester,
    ) async {
      final shelf = Shelf();
      await shelf.fill(2);
      await _open(tester, shelf);
      await tester.longPress(find.text('Film 1'));
      await tester.pumpAndSettle();
      await _tap(tester, _menuRow('Add to a collection'));
      await tester.enterText(find.byType(EditableText), 'Weekend');
      shelf.refuseChanges('collection_titles');
      await _tap(tester, find.text('Save'));
      expect(find.text("Couldn't save this."), findsOneWidget);
      expect(await _all(tester, shelf), isEmpty);
    });

    testWidgets('with no collection yet the name is asked for at once, and a '
        'message says where the title is now', (tester) async {
      final shelf = Shelf();
      await shelf.fill(2);
      await _open(tester, shelf);
      await tester.longPress(find.text('Film 1'));
      await tester.pumpAndSettle();
      await _tap(tester, _menuRow('Add to a collection'));
      await tester.enterText(find.byType(EditableText), 'Weekend');
      await _tap(tester, find.text('Save'));
      expect(find.text('Added to Weekend'), findsOneWidget);
      final one = (await _all(tester, shelf)).single;
      expect(await _titlesOf(tester, shelf, one.id), ['Film 1']);
    });

    testWidgets('a tick that is refused is taken back, and says so', (
      tester,
    ) async {
      final (_, shelf, _) = await _pump(tester);
      await _hold(tester, 'Film 4');
      await _tap(tester, _menuRow('Add to a collection'));
      shelf.refuseChanges('collection_titles');
      await _tap(tester, find.widgetWithText(CollectionRow, 'Weekend'));
      expect(_ticked(tester, 'Weekend'), isFalse);
      expect(find.text("Couldn't save this."), findsOneWidget);
    });

    testWidgets('on a TV: focus starts on the first collection, and OK ticks '
        'it', (tester) async {
      await _pump(tester, preset: _tv);
      await press(tester, 'D');
      await press(tester, 'M');
      await tester.pumpAndSettle();
      await press(tester, 'DO');
      await settleShelf(tester);
      expectFocus('collections.0');
      expect(_ticked(tester, 'Weekend'), isTrue);
      await press(tester, 'O');
      await settleShelf(tester);
      expect(_ticked(tester, 'Weekend'), isFalse);
      await press(tester, 'D');
      expectFocus('collections.new');
      await press(tester, 'D');
      expectFocus('collections-done');
    });
  });

  testWidgets('an English name keeps its beginning on a page from right to '
      'left', (tester) async {
    final (library, _, id) = await _pump(
      tester,
      textDirection: TextDirection.rtl,
    );
    TextDirection? wayOf(Type place) => tester
        .widget<Text>(
          find.descendant(
            of: find.byType(place),
            matching: find.textContaining('Weekend'),
          ),
        )
        .textDirection;

    library.container.read(appNavigatorProvider).openCollection(id).ignore();
    await settleShelf(tester);
    expect(wayOf(CollectionPage), TextDirection.ltr);
    await library.back();
    showAddToCollection(
      tester.element(find.byType(LibraryScreen)),
      filmAt(0),
    ).ignore();
    await settleShelf(tester);
    expect(wayOf(CollectionRow), TextDirection.ltr);
  });

  for (final preset in FormFactorPreset.values) {
    testWidgets('${preset.name}: a long name and 200 % text fit in the row, on '
        'the page, in its order and in the sheet', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final (library, shelf, id) = await _pump(tester, preset: preset);
      await shelf.collections.rename(
        id,
        'Donaudampfschifffahrtsgesellschaften'
        ' and so on',
      );
      await settleShelf(tester);
      expect(tester.takeException(), isNull);
      library.container.read(appNavigatorProvider).openCollection(id).ignore();
      await settleShelf(tester);
      expect(tester.takeException(), isNull);
      await _pick(tester, 'Change order');
      expect(tester.takeException(), isNull);
      await library.back();
      await library.back();
      final context = tester.element(find.byType(LibraryScreen));
      showAddToCollection(context, filmAt(0)).ignore();
      await settleShelf(tester);
      expect(tester.takeException(), isNull);
      // A phone on its side has room for one row at a time.
      final last = find.widgetWithText(CollectionRow, 'New collection');
      await tester.scrollUntilVisible(
        last,
        60,
        scrollable: find
            .ancestor(
              of: find.byType(CollectionRow).first,
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(last.hitTestable(), findsOneWidget);
    });
  }
}

/// A TV with the titles of `Weekend` as rows, and focus on the first.
Future<(LibraryHarness, Shelf, String)> _pumpPageOnTv(
  WidgetTester tester,
) async {
  final (library, shelf, id) = await _pump(tester, preset: _tv);
  await press(tester, 'O');
  await settleShelf(tester);
  expectFocus('collection.0');
  await press(tester, 'UO');
  await tester.pumpAndSettle();
  await press(tester, 'DO');
  await settleShelf(tester);
  expect(find.text('Change order'), findsOneWidget);
  expectFocus('collection-order.0');
  return (library, shelf, id);
}
