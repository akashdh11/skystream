import 'dart:ui' show TextDirection;

import 'player_metrics.dart' show DeviceClass;
import 'player_stops.dart';

/// Which of the player's stops is to have the focus. It holds what there is on
/// the screen and what has happened to the focus; what has it, a button of
/// Flutter's or one that another window draws, asks [settle] where it goes.
final class FocusRules {
  DeviceClass _device = DeviceClass.phone;
  bool _controls = false;
  List<List<PlayerStop>> _rows = const [];
  bool _seekable = false;
  bool _startOver = false;
  bool _skip = false;
  bool _unlock = false;
  List<PlayerStop> _answers = const [];

  /// The stops there are now.
  PlayerStops get stops => _stops;
  late PlayerStops _stops = _made;

  Map<PlayerBand, PlayerStop> _remembered = const {};

  /// The way in that hasn't been gone yet.
  WayIn? _comesIn;

  /// The stop that had the focus and isn't there any more.
  PlayerStop? _lost;

  PlayerStops get _made => PlayerStops(
    device: _device,
    rows: _rows,
    controls: _controls,
    seekable: _seekable,
    startOver: _startOver,
    skip: _skip,
    unlock: _unlock,
    answers: _answers,
  );

  /// Takes what there is now, while the focus is at [at]. What isn't named is as
  /// it was. Says whether that changes anything.
  bool present({
    required PlayerStop? at,
    DeviceClass? device,
    bool? controls,
    List<List<PlayerStop>>? rows,
    bool? seekable,
    bool? startOver,
    bool? skip,
    bool? unlock,
    List<PlayerStop>? answers,
  }) {
    _device = device ?? _device;
    _controls = controls ?? _controls;
    _rows = rows ?? _rows;
    _seekable = seekable ?? _seekable;
    _startOver = startOver ?? _startOver;
    _skip = skip ?? _skip;
    _unlock = unlock ?? _unlock;
    _answers = answers ?? _answers;
    final now = _made;
    if (now == _stops) return false;
    _stops = now;
    if (at != null && !now.has(at)) _lost = at;
    return true;
  }

  /// The focus is to come in by [way], where it comes in at all.
  void enter(WayIn way) => _comesIn = way;

  /// It is to go back to [stop], from where something was opened that has closed
  /// again.
  void returnTo(PlayerStop stop) {
    _lost = stop;
    // A key pressed over there brings nothing in here. What is asked by now
    // does.
    if (_comesIn != WayIn.asked) _comesIn = null;
  }

  /// Nobody goes that way while something lies over the player: a key that was
  /// pressed there brings nothing in here once it has closed.
  void dropWay() => _comesIn = null;

  /// The keys are the film's again.
  void park() {
    _comesIn = null;
    _lost = null;
  }

  /// Where [key] takes it from [at].
  PlayerStop move(
    PlayerStop at,
    StopMove key, {
    TextDirection direction = TextDirection.ltr,
  }) {
    final to = stops.move(
      StopFocus(at, _remembered),
      key,
      direction: direction,
    );
    _remembered = to.remembered;
    return to.stop;
  }

  /// The stop that is to have it, now that it is at [at]. Null: the keys are the
  /// film's.
  PlayerStop? settle(PlayerStop? at) {
    final way = _comesIn;
    final lost = _lost;
    park();
    // Nothing takes it from a card that is there.
    if (at != null && stops.answers.contains(at)) return at;
    return (way == null ? null : stops.first(way)) ??
        (lost != null
            ? stops.keep(lost)
            : at != null && stops.has(at)
            ? at
            // A remote has no Tab: with the controls up it has to be on one.
            : stops.first(WayIn.ok));
  }
}
