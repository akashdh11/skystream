/// What a device suite asks of the controls over the film. Controls that are
/// hidden have no buttons on the screen, so whether the player has one is asked
/// of the controls themselves.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:skystream/features/player/presentation/film_controls.dart';
import 'package:skystream/features/player/presentation/player_keys.dart';
import 'package:skystream/features/player/presentation/screen/player_screen.dart';
import 'package:skystream/features/player/presentation/view_models/player_bar.dart';
import 'package:skystream/features/player/presentation/view_models/player_stops.dart';

/// The controls over the film, or null while no film is up.
FilmControls? playerControls(WidgetTester tester) {
  final screen = find.byType(PlayerScreen, skipOffstage: false);
  if (screen.evaluate().isEmpty) return null;
  return (tester.state(screen) as PlayerScreenTestHooks).debugFilm;
}

/// Whether the film plays and has begun to: its bars show Pause already while it
/// is still opened, and there is no place to leave it at until its first one.
bool playerHasBegun(WidgetTester tester) {
  final screen = find.byType(PlayerScreen, skipOffstage: false);
  if (screen.evaluate().isEmpty) return false;
  final value =
      (tester.state(screen) as PlayerScreenTestHooks).debugPlayback.value;
  return value.isPlaying && value.position > Duration.zero;
}

/// Whether the player has the button [stop], on its bars or under "More",
/// shown or not.
bool playerHas(WidgetTester tester, PlayerStop stop) {
  final film = playerControls(tester);
  if (film == null) return false;
  final bar = PlayerBar.of(film.bar.value.$1, film.l10n);
  return bar.start.followedBy(bar.end).any((button) => button.id == stop);
}

/// That button on the bars, while they are up.
Finder playerButton(PlayerStop stop) => find.byKey(PlayerKeys.button(stop));
