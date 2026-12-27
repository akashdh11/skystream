/// What people who watch a film together have in the player: its button, and the
/// places for what they see over and beside the film.
library;

import 'package:flutter/widgets.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import 'running_film.dart';

part 'film_party.g.dart';

/// `lib/app` gives the one there is. Without one the player has no button for it
/// and nothing of it in its tree.
@Riverpod(keepAlive: true)
FilmParty? filmParty(Ref ref) => null;

/// The widgets are drawn over the film in the app's own window. The film's own
/// window on Windows and Linux knows no widget: what stands there is drawn in
/// `lib/features/player/presentation/osd` from what this tells as plain values.
abstract interface class FilmParty implements Listenable {
  /// Whether [film] can be watched together: a channel can't.
  bool isFor(FilmNow film);

  /// Whether a party runs, which the button shows.
  bool get isOn;

  /// What the button opens: beside the film where the window is wide, over it
  /// elsewhere. The way to begin one stands here too, and what closes it by
  /// [close]. It may fill all the room it gets: that keeps clear of the system's
  /// bars and of a keyboard already.
  Widget panel(
    BuildContext context,
    RunningFilm film, {
    required VoidCallback close,
  });

  /// At the bottom where a line ends, above Skip and above the bars while they are
  /// up. Asked only while the party [isOn] and no panel is open. It takes no touch,
  /// and its room can be as low as one line. Null for nothing.
  Widget? messages(BuildContext context, RunningFilm film);

  /// At the top in the middle, as "Waiting for Ravi", while the party [isOn]. Null
  /// for nothing.
  Widget? sign(BuildContext context, RunningFilm film);
}
