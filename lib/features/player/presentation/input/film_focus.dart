import '../view_models/player_metrics.dart' show DeviceClass;
import '../view_models/player_stops.dart';

/// The focus of the player, as whoever decides by it sees it. What there is and
/// where it goes is `FocusRules`; this has it.
abstract interface class FilmFocus {
  /// The stop that has the focus, or null while the keys are the film's.
  PlayerStop? get at;

  /// Tells what there is on the screen now. What isn't named is as it was.
  void present({
    DeviceClass? device,
    bool? controls,
    List<List<PlayerStop>>? rows,
    bool? seekable,
    bool? startOver,
    bool? skip,
    bool? unlock,
    List<PlayerStop>? answers,
  });

  /// Brings the focus in by [way], where it comes in at all. A card that asks
  /// something goes before the bars.
  void enter(WayIn way);

  /// Brings the focus back to [stop], from where something was opened that has
  /// closed again.
  void returnTo(PlayerStop stop);

  /// Gives the keys back to the film.
  void park();

  /// Moves on from the stop that has the focus.
  void move(StopMove key);
}

extension FocusOnBars on FilmFocus {
  /// [FilmFocus.at], but null on a card that asks something: there every key that
  /// isn't the card's own is still the film's.
  PlayerStop? get onBars => switch (at) {
    final stop? when !stop.onCard => stop,
    _ => null,
  };
}
