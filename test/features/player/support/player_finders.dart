/// How a player test gets at the screen: by [PlayerKeys] and the screen's own
/// hooks, never by the class of the widget that happens to draw a part.
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/presentation/film_controls.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/player/presentation/view_models/player_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';
import 'package:skystream/l10n/generated/app_localizations.dart';

/// What the screen lets a test ask it directly.
PlayerScreenTestHooks playerHooks(WidgetTester tester) =>
    tester.state(find.byType(PlayerScreen)) as PlayerScreenTestHooks;

/// Whether the bars are up, asked while there are controls to have any.
///
/// The controls are part of the question: the screen's clock is born showing,
/// so before the first picture it says yes with nothing on screen.
bool chromeShown(WidgetTester tester) {
  expect(find.byKey(PlayerKeys.controls), findsOneWidget);
  return playerHooks(tester).debugChrome.value;
}

/// The button of the bars that [stop] stands for, while the bars have room for
/// it.
Finder playerButton(PlayerStop stop) => find.byKey(PlayerKeys.button(stop));

/// The controls of the film that plays: what is drawn over it, and what a press
/// of a button does, also of one that is under "More" just now.
FilmControls filmControls(WidgetTester tester) =>
    playerHooks(tester).debugFilm!;

/// The button of the bars that is [stop], on them or under "More", or null
/// where the player has none.
BarButton? barButton(WidgetTester tester, PlayerStop stop) {
  final film = filmControls(tester);
  final bar = PlayerBar.of(film.bar.value.$1, film.l10n);
  return [
    ...bar.start,
    ...bar.end,
  ].where((button) => button.id == stop).firstOrNull;
}

/// What the start-up page's row says whose link is being opened.
Finder openingRow(AppLocalizations l10n) => find.descendant(
  of: find.byKey(PlayerKeys.startupView),
  matching: find.textContaining(l10n.playerSourceOpening),
);

/// [text] in the side panel, whether a tab, a row or a heading says it.
Finder panelText(String text) => find.descendant(
  of: find.byKey(PlayerKeys.panel),
  matching: find.text(text),
);

/// The widget keyed [key] while the focus is inside it, and null otherwise.
Widget? focusedWithin(Key key) {
  final focused = FocusManager.instance.primaryFocus?.context;
  return find
      .ancestor(
        of: find.byElementPredicate(
          (element) => identical(element, focused),
          description: 'the focused element',
          skipOffstage: false,
        ),
        matching: find.byKey(key, skipOffstage: false),
      )
      .evaluate()
      .firstOrNull
      ?.widget;
}
