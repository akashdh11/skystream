import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:nightfall/nightfall.dart' show DeviceClass;

import '../player_keys.dart';
import '../view_models/focus_rules.dart';
import '../view_models/player_stops.dart';
import 'film_focus.dart';

/// The nodes of the player's stops, and what brings the focus from one to
/// another. Which one is to have it [FocusRules] say.
///
/// As long as nothing lies over the player the focus is in it: on a stop, or on
/// [film], where the keys are the film's. So it never falls back to the page
/// under the player, or to nothing, where no key would do anything.
///
/// What is on the screen tells what there is ([present]). The rest happens once
/// that has been built: a button has to be there before it can have the focus.
final class PlayerFocus implements FilmFocus {
  PlayerFocus({bool Function()? isElsewhere}) : _isElsewhere = isElsewhere {
    FocusManager.instance.addListener(_onFocus);
  }

  /// The player itself, round all of its stops.
  final FocusNode film = FocusNode(debugLabel: PlayerKeys.keySinkFocus);

  /// Whether what stands beside the film has it, which gives it back by itself.
  final bool Function()? _isElsewhere;

  final _nodes = <PlayerStop, FocusNode>{};
  final _rules = FocusRules();
  bool _due = false;
  bool _disposed = false;

  /// The stops there are now.
  PlayerStops get stops => _rules.stops;

  @override
  PlayerStop? get at {
    for (final MapEntry(key: stop, value: node) in _nodes.entries) {
      if (node.hasFocus) return stop;
    }
    return null;
  }

  /// The node for the button that is [stop].
  FocusNode node(PlayerStop stop) => _nodes[stop] ??= FocusNode(
    debugLabel: switch (stop) {
      PlayerStop.playPause => PlayerKeys.playPauseFocus,
      PlayerStop.seekBar => PlayerKeys.seekBarFocus,
      _ => 'player-${stop.name}',
    },
  );

  /// May be called while it is built.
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
      at: at,
      device: device,
      controls: controls,
      rows: rows,
      seekable: seekable,
      startOver: startOver,
      skip: skip,
      unlock: unlock,
      answers: answers,
    );
    if (changed) _settleSoon();
  }

  @override
  void enter(WayIn way) {
    _rules.enter(way);
    _settleSoon();
  }

  @override
  void returnTo(PlayerStop stop) {
    _rules.returnTo(stop);
    _settleSoon();
  }

  @override
  void park() {
    _rules.park();
    film.requestFocus();
  }

  @override
  void move(StopMove key) {
    final from = at;
    final context = film.context;
    if (from == null || context == null) return;
    node(_rules.move(from, key, direction: Directionality.of(context)))
        .requestFocus();
  }

  void _settleSoon() {
    if (_due || _disposed) return;
    _due = true;
    SchedulerBinding.instance
      ..addPostFrameCallback((_) {
        _due = false;
        if (!_disposed) _settle();
      })
      ..ensureVisualUpdate();
  }

  void _settle() {
    // A panel or a dialog over the player has a focus of its own.
    if (_covered || (_isElsewhere?.call() ?? false)) return _rules.dropWay();
    final to = _rules.settle(at);
    final node = to == null ? film : this.node(to);
    // Not in the tree yet: a request now would wait for it, and take the focus
    // whenever it comes.
    final target = node.context == null ? film : node;
    if (!target.hasPrimaryFocus) target.requestFocus();
  }

  /// Only for when the frame is done: a node keeps the context of a player that
  /// is being taken down, and nothing can be looked up from that.
  bool get _covered {
    final context = film.context;
    return context == null ||
        !context.mounted ||
        !(ModalRoute.of(context)?.isCurrent ?? true);
  }

  /// Something else let go of the focus, or took it: a panel that closed, or a
  /// window that came back.
  void _onFocus() {
    if (!film.hasFocus) _settleSoon();
  }

  void dispose() {
    _disposed = true;
    FocusManager.instance.removeListener(_onFocus);
    for (final node in _nodes.values) {
      node.dispose();
    }
    film.dispose();
  }
}
