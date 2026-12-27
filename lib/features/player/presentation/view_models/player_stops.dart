import 'dart:ui' show TextDirection;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:nightfall/nightfall.dart' show DeviceClass;

/// What can be pressed over a film, and so can have the focus: the buttons of the
/// bars, and the answers to what the player asks.
///
/// The buttons in the middle of a phone's picture are none, as today: a keyboard
/// has Space, K, J and L for them.
enum PlayerStop {
  back,

  /// The offer of another place in the film: to start over, or to go on from
  /// another device's.
  startOver,
  skip,
  seekBar,
  playPause,
  previous,
  next,
  clock,
  goLive,
  people,
  options,
  volume,
  torrentFiles,
  speed,
  lock,
  pip,
  torrentStats,
  rotate,
  resize,
  more,
  fullscreen,

  /// On a locked screen, where it is the only one.
  unlock,

  // The answers of a card, see `PlayerPrompt.answers`.
  playNext,
  notNext,
  startAgain,
  close;

  /// Whether it is on a card that asks something. Such a card keeps the focus
  /// among its own.
  bool get onCard => switch (this) {
    playNext || notNext || startAgain || close => true,
    _ => false,
  };

  /// Whether it answers what the player asks, on a card or beside the bars.
  bool get isAnswer => this == skip || this == startOver || onCard;

  /// Whether it follows the film and not the script: these stand in the same
  /// order in every language, everything else is mirrored in Arabic.
  bool get followsFilm => switch (this) {
    playPause || previous || next => true,
    _ => false,
  };
}

/// The bands of stops, from the top of the window to the bottom.
enum PlayerBand {
  title,
  startOver,
  skip,
  seekBar,
  buttons,

  /// The second row of buttons on an upright phone.
  secondRow,
  unlock,
}

/// What brings the focus in.
enum WayIn {
  /// OK, Play/Pause or a gamepad's shoulder button, which show the controls.
  ok,

  /// Up or Down on a remote, which show them without pausing.
  upOrDown,
  tab,
  shiftTab,

  /// Something came up by itself, and nobody pressed a key.
  appearing,

  /// So did a card, and it waits for its answer.
  asked,
}

/// A key that moves the focus.
enum StopMove { left, right, up, down, tab, shiftTab }

/// Where the focus is, and where it was last in each band it has been in.
@immutable
final class StopFocus {
  const StopFocus(this.stop, [this.remembered = const {}]);

  final PlayerStop stop;
  final Map<PlayerBand, PlayerStop> remembered;

  List<Object?> get _fields => [
    stop,
    for (final band in PlayerBand.values) remembered[band],
  ];

  @override
  bool operator ==(Object other) =>
      other is StopFocus && listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);
}

/// Where the focus can stop over a film just now, and where a key takes it. The
/// keys move in it the same way on every device; mpv's window has no focus of its
/// own at all.
@immutable
final class PlayerStops {
  /// [rows] are the rows of buttons with the clock in its place, as
  /// `FittedBar.stops` gives them. [startOver] is true while another place is
  /// offered above the seek bar: in the row it is one of [rows]. [seekable] is
  /// false for a live channel without a window and for a source that can't seek.
  /// [unlock] is true while the chip is up that unlocks the screen. [answers] are
  /// those of the card that asks something, while one is up.
  factory PlayerStops({
    required DeviceClass device,
    required List<List<PlayerStop>> rows,
    bool controls = true,
    bool startOver = false,
    bool skip = false,
    bool seekable = true,
    bool unlock = false,
    List<PlayerStop> answers = const [],
  }) {
    final tv = device == DeviceClass.tv;
    return PlayerStops._(
      tv: tv,
      controls: controls,
      answers: answers,
      bands: {
        // A remote has a Back of its own.
        if (controls && !tv) PlayerBand.title: const [PlayerStop.back],
        if (controls && startOver)
          PlayerBand.startOver: const [PlayerStop.startOver],
        // With the controls hidden, the chip is all there can be.
        if (skip) PlayerBand.skip: const [PlayerStop.skip],
        if (controls && seekable)
          PlayerBand.seekBar: const [PlayerStop.seekBar],
        if (controls)
          for (final (index, row) in rows.indexed)
            if (row.isNotEmpty)
              index == 0 ? PlayerBand.buttons : PlayerBand.secondRow: row,
        if (unlock) PlayerBand.unlock: const [PlayerStop.unlock],
      },
    );
  }

  const PlayerStops._({
    required bool tv,
    required bool controls,
    required this.answers,
    required this.bands,
  }) : _tv = tv,
       _controls = controls;

  final bool _tv;
  final bool _controls;

  /// What the card that is up can be answered, as it is read. No key leads there
  /// from the bars, and none away.
  final List<PlayerStop> answers;

  /// The bands there are, top to bottom, each with its stops as they are read.
  final Map<PlayerBand, List<PlayerStop>> bands;

  Iterable<PlayerStop> get _all => bands.values.expand((band) => band);

  bool has(PlayerStop stop) => _all.contains(stop) || answers.contains(stop);

  PlayerStop? _there(PlayerStop stop) => has(stop) ? stop : null;

  /// The stop that gets the focus when it comes in by [way]. Null: nothing has
  /// it, and the keys go on doing what they do for the film.
  PlayerStop? first(WayIn way) => switch (way) {
    WayIn.asked => answers.firstOrNull,
    // OK is still the film's, everything else looks for what is asked.
    WayIn.tab ||
    WayIn.shiftTab ||
    WayIn.upOrDown when answers.isNotEmpty => answers.first,
    WayIn.tab => _all.firstOrNull,
    WayIn.shiftTab => _all.lastOrNull,
    // Everywhere else only Tab brings it in: once a button has it, the arrows
    // don't seek any more.
    _ when !_tv => null,
    WayIn.ok => _there(PlayerStop.playPause),
    WayIn.upOrDown => _there(PlayerStop.skip) ?? _there(PlayerStop.playPause),
    // Only the chip takes it, and only from a viewer who does nothing else.
    WayIn.appearing => _controls ? null : _there(PlayerStop.skip),
  };

  /// Where [key] takes the focus. Left and Right go along what is drawn, Up and
  /// Down to the next band, to the stop it was on last there or else to the
  /// first. All four stay at the ends. Tab goes through every stop as it is
  /// read, and round. On a card they all go along its answers, and stay at the
  /// ends.
  ///
  /// On the seek bar Left and Right seek, and here they stay.
  StopFocus move(
    StopFocus focus,
    StopMove key, {
    TextDirection direction = TextDirection.ltr,
  }) {
    if (answers.contains(focus.stop)) {
      final mirrored = direction == TextDirection.rtl;
      final by = switch (key) {
        StopMove.up || StopMove.shiftTab => -1,
        StopMove.down || StopMove.tab => 1,
        StopMove.left => mirrored ? 1 : -1,
        StopMove.right => mirrored ? -1 : 1,
      };
      final to = answers.indexOf(focus.stop) + by;
      return StopFocus(
        answers[to.clamp(0, answers.length - 1)],
        focus.remembered,
      );
    }
    final here = bands.keys
        .where((band) => bands[band]!.contains(focus.stop))
        .firstOrNull;
    if (here == null) return focus;

    PlayerStop step(List<PlayerStop> stops, int by) =>
        stops[(stops.indexOf(focus.stop) + by).clamp(0, stops.length - 1)];
    PlayerStop round(int by) {
      final all = _all.toList();
      return all[(all.indexOf(focus.stop) + by) % all.length];
    }

    PlayerStop across(int by) {
      final order = bands.keys.toList();
      final index = order.indexOf(here) + by;
      if (index < 0 || index >= order.length) return focus.stop;
      final stops = bands[order[index]]!;
      final last = focus.remembered[order[index]];
      return last != null && stops.contains(last) ? last : stops.first;
    }

    final stop = switch (key) {
      StopMove.left => step(_drawn(bands[here]!, direction), -1),
      StopMove.right => step(_drawn(bands[here]!, direction), 1),
      StopMove.up => across(-1),
      StopMove.down => across(1),
      StopMove.tab => round(1),
      StopMove.shiftTab => round(-1),
    };
    return StopFocus(stop, {...focus.remembered, here: focus.stop});
  }

  /// [stops] from left to right as they stand on the screen.
  static List<PlayerStop> _drawn(
    List<PlayerStop> stops,
    TextDirection direction,
  ) => direction == TextDirection.ltr
      ? stops
      : [
          ...stops.reversed.where((stop) => !stop.followsFilm),
          ...stops.where((stop) => stop.followsFilm),
        ];

  /// Where the focus is that was on [stop]: there, or, when that has gone, on
  /// Play/Pause on a TV whose controls are up. Everywhere else nothing has it
  /// then, so Space and OK play and pause again.
  PlayerStop? keep(PlayerStop stop) =>
      _there(stop) ?? (_tv ? _there(PlayerStop.playPause) : null);

  List<Object?> get _fields => [
    _tv,
    _controls,
    ...answers,
    for (final MapEntry(:key, :value) in bands.entries) ...[key, ...value],
  ];

  @override
  bool operator ==(Object other) =>
      other is PlayerStops && listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);
}
