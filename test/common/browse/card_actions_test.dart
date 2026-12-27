// Plan 3E (Task 3E-5; Ruling 3E-11; R3-35 to R3-38, LIB-21 to LIB-24): a
// card's actions, as data, and the one presenter that shows them.
//
// - cardActionsOf: a poster's are View details, Add to a collection, then Add
//   to bookmarks, or Remove from bookmarks when it is bookmarked, in sentence case
//   (viewDetailsAction, Ruling 3E-42, M5); Continue watching's are View
//   details, then Remove from history, in sentence case too
//   (removeFromHistoryAction, Ruling 3E-43(c)).
//   View details is first, a harmless first row (1C Ruling 131), with focus
//   as the menu opens, so Enter picks it: the kit keeps Enter for the
//   focused row, so its hint alone says so.
//   Delete picks the remove action, with its hint; Add to bookmarks has none.
//   A synced card's are View details, then Remove from Trakt, destructive
//   (removeFromTraktAction; plan 3H, Ruling 3H-11, R3-35).
// - showCardActions: the kit's menu (showNfMenu), at the pointer on a
//   desktop and a tablet, as a sheet on a phone and as the side panel on a
//   TV, answering the action picked, or null when dismissed; one at a time
//   (Ruling 3E-42, M1).
//
// The strings are English unless a case says otherwise; Hindi and Kannada
// are the planner's, for the owner's language pass.
import 'dart:async' show unawaited;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightfall/nightfall.dart'
    show
        NfButton,
        NfIcons,
        NfMenuAction,
        NfMenuRow,
        NfPopoverSurface,
        NfSheetSurface,
        NfTvPanelSurface;
import 'package:sky_test/sky_test.dart'
    show FormFactorPreset, focusedStopId, press;
import 'package:skystream/common/browse/card_actions.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';
import 'package:skystream/l10n/generated/app_localizations_en.dart';

import '../../support/app_golden.dart';

final _english = AppLocalizationsEn();

/// The app's strings in [language].
AppLocalizations _l10n([String language = 'en']) =>
    lookupAppLocalizations(Locale(language));

/// What a case reads of each action: its value, label, glyph, whether it is
/// destructive, its hint and its shortcut's key.
List<(CardAction, String, IconData?, bool, String?, LogicalKeyboardKey?)>
_shapeOf(List<NfMenuAction<CardAction>> actions) => [
  for (final action in actions)
    (
      action.value,
      action.label,
      action.icon,
      action.danger,
      action.hint,
      action.shortcut?.trigger,
    ),
];

/// The open menu's row that says [label].
Finder _menuRow(String label) => find.widgetWithText(NfMenuRow, label);

/// A poster's actions, as a case gives them to the menu.
List<NfMenuAction<CardAction>> get _posterActions =>
    cardActionsOf(CardKind.poster, _l10n());

/// Pumps a page laid out like [preset] whose one control, Open, focused as
/// it builds, opens [actions] titled Dune, at [at] when it is given; then
/// opens it, as Enter on Open does. The future of the menu is given.
Future<Future<CardAction?>> _open(
  WidgetTester tester, {
  required List<NfMenuAction<CardAction>> actions,
  FormFactorPreset preset = FormFactorPreset.phonePortrait,
  Offset? at,
  String? subtitle,
  String title = 'Dune',
  Locale? locale,
}) async {
  late Future<CardAction?> picked;
  await pumpAppScreen(
    tester,
    Builder(
      builder: (context) => Center(
        child: NfButton(
          label: 'Open',
          stopId: 'opener',
          autofocus: true,
          onPressed: () => picked = showCardActions(
            context,
            actions: actions,
            title: title,
            subtitle: subtitle,
            at: at,
          ),
        ),
      ),
    ),
    preset: preset,
    locale: locale,
  );
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
  return picked;
}

/// Asks for a card menu of [title] over [page], and gives whether it
/// answered within the frame that follows, and with what. A request the one
/// menu at a time refuses answers at once (Ruling 3E-42, M1); its answer is
/// noted, never awaited, so a second menu that opens fails a case at once,
/// rather than at its timeout (Ruling 3E-44, M4).
Future<({bool answered, CardAction? answer})> _askedOnce(
  WidgetTester tester,
  BuildContext page,
  String title,
) async {
  var answered = false;
  CardAction? answer;
  unawaited(
    showCardActions(page, actions: _posterActions, title: title).then((got) {
      answered = true;
      answer = got;
    }),
  );
  await tester.pump();
  return (answered: answered, answer: answer);
}

void main() {
  setUpAll(loadAppTestFonts);

  test(
    "on a collection's page Delete takes the title out of it, and the bookmark "
    'goes by its own row alone',
    () {
      final actions = cardActionsOf(
        CardKind.poster,
        _l10n(),
        bookmarked: true,
        inCollection: true,
      );
      expect(
        [
          for (final action in actions)
            (action.value, action.shortcut?.trigger, action.hint),
        ],
        [
          (CardAction.viewDetails, null, 'Enter'),
          (CardAction.addToCollection, null, null),
          (CardAction.takeOutOfCollection, LogicalKeyboardKey.delete, 'Del'),
          (CardAction.removeBookmark, null, null),
        ],
      );
      expect(actions[2].label, 'Remove from this collection');
    },
  );

  test("on TMDB's watchlist Delete takes the title off it", () {
    final actions = cardActionsOf(CardKind.tmdbWatchlist, _l10n());
    expect(
      [
        for (final action in actions)
          (action.value, action.label, action.shortcut?.trigger),
      ],
      [
        (CardAction.viewDetails, 'View details', null),
        (CardAction.addToCollection, 'Add to a collection', null),
        (
          CardAction.removeFromTmdbWatchlist,
          'Remove from TMDB watchlist',
          LogicalKeyboardKey.delete,
        ),
      ],
    );
  });

  test("a poster's actions are View details, Add to a collection, then Add to "
      'bookmarks, or Remove from bookmarks when bookmarked', () {
    final l10n = _l10n();
    expect(_shapeOf(cardActionsOf(CardKind.poster, l10n)), [
      (
        CardAction.viewDetails,
        'View details',
        NfIcons.info,
        false,
        'Enter',
        null,
      ),
      (
        CardAction.addToCollection,
        'Add to a collection',
        NfIcons.library,
        false,
        null,
        null,
      ),
      (
        CardAction.addBookmark,
        'Add to bookmarks',
        NfIcons.bookmark,
        false,
        null,
        null,
      ),
    ]);
    expect(_shapeOf(cardActionsOf(CardKind.poster, l10n, bookmarked: true)), [
      (
        CardAction.viewDetails,
        'View details',
        NfIcons.info,
        false,
        'Enter',
        null,
      ),
      (
        CardAction.addToCollection,
        'Add to a collection',
        NfIcons.library,
        false,
        null,
        null,
      ),
      (
        CardAction.removeBookmark,
        'Remove from bookmarks',
        NfIcons.bookmarked,
        false,
        'Del',
        LogicalKeyboardKey.delete,
      ),
    ]);
    // In Hindi and Kannada, their own words, View details the existing
    // key's own, as neither script has case (Ruling 3E-42, M5); the key
    // hints stay in Latin letters, as keyboards print them.
    for (final (language, details, sort, add, remove) in [
      (
        'hi',
        'विवरण देखें',
        'संग्रह में जोड़ें',
        'बुकमार्क में जोड़ें',
        'बुकमार्क से हटाएं',
      ),
      (
        'kn',
        'ವಿವರಗಳನ್ನು ವೀಕ್ಷಿಸಿ',
        'ಸಂಗ್ರಹಕ್ಕೆ ಸೇರಿಸಿ',
        'ಬುಕ್‌ಮಾರ್ಕ್‌ಗಳಿಗೆ ಸೇರಿಸಿ',
        'ಬುಕ್‌ಮಾರ್ಕ್‌ಗಳಿಂದ ತೆಗೆದುಹಾಕಿ',
      ),
    ]) {
      final words = _l10n(language);
      expect(
        [
          for (final action in cardActionsOf(CardKind.poster, words))
            action.label,
        ],
        [details, sort, add],
        reason: language,
      );
      expect(words.viewDetailsAction, words.viewDetails, reason: language);
      final removing = cardActionsOf(CardKind.poster, words, bookmarked: true);
      expect(
        [removing.last.label, removing.first.hint, removing.last.hint],
        [remove, 'Enter', 'Del'],
        reason: language,
      );
    }
  });

  test("Continue watching's are View details then Remove from history, in "
      'sentence case, in en, hi and kn (Ruling 3E-43(c))', () {
    final l10n = _l10n();
    final shapes = [
      (
        CardAction.viewDetails,
        'View details',
        NfIcons.info,
        false,
        'Enter',
        null,
      ),
      (
        CardAction.removeFromHistory,
        'Remove from history',
        NfIcons.trash,
        true,
        'Del',
        LogicalKeyboardKey.delete,
      ),
    ];
    expect(_shapeOf(cardActionsOf(CardKind.continueWatching, l10n)), shapes);
    // A bookmark says nothing to Continue watching's card.
    expect(
      _shapeOf(
        cardActionsOf(CardKind.continueWatching, l10n, bookmarked: true),
      ),
      shapes,
    );
    // The title-cased keys stay, for their other uses.
    expect(
      [l10n.viewDetails, l10n.removeFromHistory],
      [_english.viewDetails, _english.removeFromHistory],
    );
    // In Hindi and Kannada, the existing keys' own words, as neither script
    // has case; the key hints stay in Latin letters.
    for (final (language, details, remove) in [
      ('hi', 'विवरण देखें', 'हिस्ट्री से हटाएं'),
      ('kn', 'ವಿವರಗಳನ್ನು ವೀಕ್ಷಿಸಿ', 'ಇತಿಹಾಸದಿಂದ ತೆಗೆದುಹಾಕಿ'),
    ]) {
      final words = _l10n(language);
      final actions = cardActionsOf(CardKind.continueWatching, words);
      expect(
        [for (final action in actions) action.label],
        [details, remove],
        reason: language,
      );
      expect(
        [words.viewDetailsAction, words.removeFromHistoryAction],
        [words.viewDetails, words.removeFromHistory],
        reason: language,
      );
      expect(
        [actions.first.hint, actions.last.hint],
        ['Enter', 'Del'],
        reason: language,
      );
    }
  });

  test("a synced card's menu is View details, then Remove from Trakt, "
      'destructive, Delete its shortcut and Del its hint', () {
    final l10n = _l10n();
    final shapes = [
      (
        CardAction.viewDetails,
        'View details',
        NfIcons.info,
        false,
        'Enter',
        null,
      ),
      (
        CardAction.removeFromTrakt,
        'Remove from Trakt',
        NfIcons.trash,
        true,
        'Del',
        LogicalKeyboardKey.delete,
      ),
    ];
    expect(_shapeOf(cardActionsOf(CardKind.synced, l10n)), shapes);
    // A bookmark says nothing to a synced card.
    expect(
      _shapeOf(cardActionsOf(CardKind.synced, l10n, bookmarked: true)),
      shapes,
    );
    // In Hindi and Kannada, Ruling 3H-14's words, "Trakt" a name in Latin
    // letters; the key hints stay in Latin letters, as keyboards print them.
    for (final (language, details, remove) in [
      ('hi', 'विवरण देखें', 'Trakt से हटाएं'),
      ('kn', 'ವಿವರಗಳನ್ನು ವೀಕ್ಷಿಸಿ', 'Trakt ನಿಂದ ತೆಗೆದುಹಾಕಿ'),
    ]) {
      final actions = cardActionsOf(CardKind.synced, _l10n(language));
      expect(
        [for (final action in actions) action.label],
        [details, remove],
        reason: language,
      );
      expect(
        [
          for (final (value, _, icon, danger, hint, key) in _shapeOf(actions))
            (value, icon, danger, hint, key),
        ],
        [
          for (final (value, _, icon, danger, hint, key) in shapes)
            (value, icon, danger, hint, key),
        ],
        reason: language,
      );
    }
  });

  testWidgets('Enter is View details and Delete the remove action, each with '
      'its hint; Add to bookmarks has none', (tester) async {
    final l10n = _l10n();
    final adding = cardActionsOf(CardKind.poster, l10n);
    final removing = cardActionsOf(CardKind.poster, l10n, bookmarked: true);
    final history = cardActionsOf(CardKind.continueWatching, l10n);
    // View details is first, with focus as the menu opens, so Enter picks
    // it: the kit keeps Enter for the focused row, and the row's hint says
    // so. Delete picks the remove action wherever focus is.
    for (final actions in [adding, removing, history]) {
      expect(
        [actions.first.value, actions.first.hint, actions.first.shortcut],
        [CardAction.viewDetails, 'Enter', null],
      );
    }
    for (final remove in [removing.last, history.last]) {
      expect(remove.hint, 'Del');
      expect(remove.shortcut?.trigger, LogicalKeyboardKey.delete);
      expect(
        [
          remove.shortcut?.control,
          remove.shortcut?.shift,
          remove.shortcut?.alt,
          remove.shortcut?.meta,
        ],
        [false, false, false, false],
      );
    }
    expect([adding.last.hint, adding.last.shortcut], [null, null]);

    // On a desktop the hints show at the rows' ends; Enter picks View
    // details, and Delete the remove action, with focus on the first row.
    var picked = await _open(
      tester,
      actions: removing,
      preset: FormFactorPreset.desktop,
      at: const Offset(400, 300),
    );
    expect(find.text('Enter'), findsOneWidget);
    expect(find.text('Del'), findsOneWidget);
    expect(focusedStopId(), 'menu.0');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(await picked, CardAction.viewDetails);
    for (final (actions, remove) in [
      (removing, CardAction.removeBookmark),
      (history, CardAction.removeFromHistory),
    ]) {
      picked = await _open(
        tester,
        actions: actions,
        preset: FormFactorPreset.desktop,
        at: const Offset(400, 300),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.delete);
      await tester.pumpAndSettle();
      expect(await picked, remove);
    }
    // Delete picks nothing in a menu with no remove action.
    picked = await _open(
      tester,
      actions: adding,
      preset: FormFactorPreset.desktop,
      at: const Offset(400, 300),
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.delete);
    await tester.pumpAndSettle();
    expect(find.byType(NfPopoverSurface), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(await picked, isNull);
  });

  testWidgets("a name that ends in a sign keeps the sign at its end in the "
      "menu's heading, on a page from right to left", (tester) async {
    for (final (locale, name) in [
      (const Locale('ar'), '\u2068Rig One+\u2069'),
      (null, 'Rig One+'),
    ]) {
      await _open(
        tester,
        actions: _posterActions,
        title: 'Rig One+',
        locale: locale,
      );
      expect(
        find.descendant(
          of: find.byType(NfSheetSurface),
          matching: find.text(name),
        ),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
    }
  });

  testWidgets("showCardActions opens the kit's menu, at the pointer on a "
      'desktop and a tablet, as a sheet on a phone and a side panel on a TV, '
      'and answers the action picked', (tester) async {
    // A desktop: a popover with its start corner at the pointer, 248 wide;
    // the title names it and is not drawn.
    var picked = await _open(
      tester,
      actions: _posterActions,
      preset: FormFactorPreset.desktop,
      at: const Offset(400, 300),
    );
    final popover = tester.getRect(find.byType(NfPopoverSurface));
    expect([popover.topLeft, popover.width], [const Offset(400, 300), 248]);
    expect(find.text('Dune'), findsNothing);
    await tester.tap(_menuRow('Add to bookmarks'));
    await tester.pumpAndSettle();
    expect(await picked, CardAction.addBookmark);

    // A phone: a sheet headed by the title, and the subtitle when given.
    picked = await _open(tester, actions: _posterActions, subtitle: '2021');
    expect(find.byType(NfSheetSurface), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(NfSheetSurface),
        matching: find.text('Dune'),
      ),
      findsOneWidget,
    );
    expect(find.text('2021'), findsOneWidget);
    // The hints are for a keyboard's devices: a sheet draws none.
    expect(find.text('Enter'), findsNothing);
    await tester.tap(_menuRow('View details'));
    await tester.pumpAndSettle();
    expect(await picked, CardAction.viewDetails);

    // A tablet, held upright, its window a medium one: a popover too, at the
    // pointer, as a long press asks for it (Explore's touch step 6), never
    // a sheet (Task 3F-17, fix round 1); the title names it and is not
    // drawn.
    picked = await _open(
      tester,
      actions: _posterActions,
      preset: FormFactorPreset.tabletPortrait,
      at: const Offset(400, 300),
    );
    expect(find.byType(NfSheetSurface), findsNothing);
    expect(find.byType(NfPopoverSurface), findsOneWidget);
    final tablet = tester.getRect(find.byType(NfPopoverSurface));
    expect([tablet.topLeft, tablet.width], [const Offset(400, 300), 248]);
    expect(find.text('Dune'), findsNothing);
    await tester.tap(_menuRow('View details'));
    await tester.pumpAndSettle();
    expect(await picked, CardAction.viewDetails);

    // A TV: the side panel, 360 wide, titled, answering OK on the focused
    // row.
    picked = await _open(
      tester,
      actions: cardActionsOf(CardKind.poster, _l10n(), bookmarked: true),
      preset: FormFactorPreset.tv,
    );
    final panel = find.byType(NfTvPanelSurface);
    expect(panel, findsOneWidget);
    expect(tester.getSize(panel).width, 360);
    expect(
      find.descendant(of: panel, matching: find.text('Dune')),
      findsOneWidget,
    );
    expect(focusedStopId(), 'menu.0');
    await press(tester, 'DDO');
    await tester.pumpAndSettle();
    expect(await picked, CardAction.removeBookmark);

    // Dismissed, by Esc: null.
    picked = await _open(tester, actions: _posterActions);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(NfSheetSurface), findsNothing);
    expect(await picked, isNull);
  });

  testWidgets('one card menu at a time: a second request in the frame of the '
      'first, or while it is open, answers null and opens nothing; once it '
      'answers, a request opens one again (Ruling 3E-42, M1)', (tester) async {
    late BuildContext page;
    await pumpAppScreen(
      tester,
      Builder(
        builder: (context) {
          page = context;
          return const SizedBox.expand();
        },
      ),
      preset: FormFactorPreset.tv,
    );
    // Two in one frame: one panel, and the second answered at once, with
    // nothing.
    final first = showCardActions(page, actions: _posterActions, title: 'Dune');
    expect(await _askedOnce(tester, page, 'Arrival'), (
      answered: true,
      answer: null,
    ));
    await tester.pumpAndSettle();
    expect(find.byType(NfTvPanelSurface), findsOneWidget);
    expect(find.text('Arrival'), findsNothing);
    // One while it is open, as a press that comes while a card reads its
    // bookmark state: nothing more.
    expect(await _askedOnce(tester, page, 'Arrival'), (
      answered: true,
      answer: null,
    ));
    await tester.pumpAndSettle();
    expect(find.byType(NfTvPanelSurface), findsOneWidget);
    // OK picks in the one panel, and nothing is left standing.
    expect(focusedStopId(), 'menu.0');
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(await first, CardAction.viewDetails);
    expect(find.byType(NfTvPanelSurface), findsNothing);
    // Once it answered, a request opens one again.
    final again = showCardActions(page, actions: _posterActions, title: 'Dune');
    await tester.pumpAndSettle();
    expect(find.byType(NfTvPanelSurface), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.select);
    await tester.pumpAndSettle();
    expect(await again, CardAction.viewDetails);
  });
  test('one that is only suggested has Not interested too, the last', () {
    final actions = cardActionsOf(CardKind.poster, _l10n(), suggested: true);
    expect(
      _shapeOf(actions.sublist(0, actions.length - 1)),
      _shapeOf(_posterActions),
    );
    expect(_shapeOf([actions.last]), [
      (
        CardAction.notInterested,
        'Not interested',
        NfIcons.eyeOff,
        false,
        null,
        null,
      ),
    ]);
  });
}
