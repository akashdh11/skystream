import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show TextDirection;

import '../input/film_focus.dart';
import '../view_models/focus_rules.dart';
import '../view_models/player_metrics.dart' show DeviceClass;
import '../view_models/player_stops.dart';

/// The focus of the player on mpv's screen, which has none of its own: which
/// stop has it. [FocusRules] say which is to, as in the app's own window.
///
/// Nothing has to be built before a stop can have it. So it is there at once,
/// and the next key finds it.
final class OsdFocus extends ChangeNotifier
    implements FilmFocus, ValueListenable<PlayerStop?> {
  OsdFocus({required this._direction});

  /// Which way the viewer's script runs.
  final TextDirection Function() _direction;
  final _rules = FocusRules();
  PlayerStop? _at;
  bool _isDisposed = false;

  /// The stops there are now.
  PlayerStops get stops => _rules.stops;

  @override
  PlayerStop? get at => _at;

  @override
  PlayerStop? get value => _at;

  @override
  void present({
    DeviceClass? device,
    bool? controls,
    List<List<PlayerStop>>? rows,
    bool? seekable,
    bool? startOver,
    bool? skip,
    bool? unlock,
    List<PlayerStop>? answers,
  }) {
    final changed = _rules.present(
      at: _at,
      device: device,
      controls: controls,
      rows: rows,
      seekable: seekable,
      startOver: startOver,
      skip: skip,
      unlock: unlock,
      answers: answers,
    );
    if (changed) _settle();
  }

  @override
  void enter(WayIn way) {
    _rules.enter(way);
    _settle();
  }

  @override
  void returnTo(PlayerStop stop) {
    _rules.returnTo(stop);
    _settle();
  }

  @override
  void park() {
    _rules.park();
    _give(null);
  }

  @override
  void move(StopMove key) {
    final from = _at;
    if (from != null) _give(_rules.move(from, key, direction: _direction()));
  }

  void _settle() => _give(_rules.settle(_at));

  void _give(PlayerStop? stop) {
    if (stop == _at || _isDisposed) return;
    _at = stop;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
