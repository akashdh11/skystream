import 'dart:async' show Timer, unawaited;
import 'dart:math' as math;

import 'package:flutter/foundation.dart'
    show ChangeNotifier, ValueListenable, immutable, listEquals;
import 'package:nightfall/nightfall.dart' show DeviceClass;

import '../../../../l10n/generated/app_localizations.dart';
import 'player_bar.dart' show speedText;

/// What a dial sets.
enum DialKind { speed, volume }

/// The speed or the volume as somebody sets it: one value in large figures, −
/// and + beside a slider, and the values that are worth one press.
///
/// Every number is a whole one: the volume in percent, the speed in hundredths,
/// so that 1.25x is 125.
@immutable
final class ValueDial {
  const ValueDial._({
    required this.kind,
    required this.title,
    required this.value,
    required this.min,
    required this.max,
    required this.presets,
  });

  /// How fast the film plays, within what the engine can: an iPhone stops at 2x
  /// for some streams. Null when there is nothing to choose.
  static ValueDial? speed(
    AppLocalizations l10n, {
    required double rate,
    required double minRate,
    required double maxRate,
  }) {
    // Inwards to a whole step. The sums are of doubles: 1.15 * 100 is not 115.
    final min = (_hundredths(math.max(minRate, 0.25)) / step).ceil() * step;
    final max = (_hundredths(math.min(maxRate, 4)) / step).floor() * step;
    if (min >= max) return null;
    return ValueDial._(
      kind: DialKind.speed,
      title: l10n.playbackSpeed,
      value: _hundredths(rate).clamp(min, max),
      min: min,
      max: max,
      presets: [
        for (final speed in const [50, 100, 125, 150, 200, 300, 400])
          if (speed >= min && speed <= max) speed,
      ],
    );
  }

  /// How loud it is, from [min], which is 100 on a TV: what is below is the
  /// TV's own. [max] is the viewer's "Maximum volume", or less where the engine
  /// can't. Null when there is nothing to choose.
  static ValueDial? volume(
    AppLocalizations l10n, {
    required int level,
    required int min,
    required int max,
  }) {
    final least = (min / step).ceil() * step;
    final most = (max / step).floor() * step;
    if (least >= most) return null;
    return ValueDial._(
      kind: DialKind.volume,
      title: l10n.volume,
      value: level.clamp(least, most),
      min: least,
      max: most,
      // Five, evenly spread, whatever the range.
      presets: {
        for (var i = 0; i < 5; i++)
          ((least + (most - least) * i / 4) / step).round() * step,
      }.toList(growable: false),
    );
  }

  static int _hundredths(double rate) => (rate * 100).round();

  /// One press of − or +: 5 % of the volume, and 0.05 of the speed.
  static const int step = 5;

  final DialKind kind;

  /// What it sets, in words.
  final String title;
  final int value;
  final int min;
  final int max;

  /// The values that are worth one press.
  final List<int> presets;

  /// [value] as the viewer reads it: "1.25x", "150%".
  String textOf(int value) => switch (kind) {
    DialKind.speed => speedText(value / 100),
    DialKind.volume => '$value%',
  };

  /// Whether the sound is made louder than it was recorded, which can distort.
  bool get warns => kind == DialKind.volume && value > 100;

  bool get atStart => value <= min;
  bool get atEnd => value >= max;

  /// The value one press of + (1) or − (-1) further, or null at the end. A
  /// value between two steps, from a swipe say, goes to the nearest one that
  /// way.
  int? next(int direction) {
    final steps = value / step;
    final to = direction > 0
        ? (steps.floor() + 1) * step
        : (steps.ceil() - 1) * step;
    final within = to.clamp(min, max);
    return within == value ? null : within;
  }

  /// The preset that the value is, or as good as: a value less than half a step
  /// away looks the same. Null between two.
  int? get chosen {
    for (final preset in presets) {
      if ((value - preset).abs() * 2 < step) return preset;
    }
    return null;
  }

  /// The preset that the arrows come to from − and +: the chosen one, or the
  /// one next to it. Null where there are none.
  int? get nearest {
    int? best;
    for (final preset in presets) {
      if (best == null || (value - preset).abs() < (value - best).abs()) {
        best = preset;
      }
    }
    return best;
  }

  /// Where the focus starts for a remote and a keyboard: on +, or on − when
  /// there is no more.
  int get firstStep => atEnd ? -1 : 1;

  ValueDial at(int value) => ValueDial._(
    kind: kind,
    title: title,
    value: value.clamp(min, max),
    min: min,
    max: max,
    presets: presets,
  );

  /// How long a held − or + waits for its next step, after [steps] that it has
  /// taken by itself: a moment before the first, then ten a second, and twice as
  /// many after a second.
  static Duration untilNext(int steps) => switch (steps) {
    0 => const Duration(milliseconds: 400),
    <= 10 => const Duration(milliseconds: 100),
    _ => const Duration(milliseconds: 50),
  };

  /// [presets] by rows that all have as many places, for a dial that is [width]
  /// wide inside and presets that need [each] at the least.
  ///
  /// One row, which a remote walks from end to end, or as few as there can be.
  /// They have no gap between them here: what is pressed is as wide as its
  /// place, whatever is drawn in it.
  List<List<int>> rows({required double width, required double each}) {
    final fit = math.max(1, (width / each).floor());
    final rows = (presets.length / fit).ceil();
    final places = (presets.length / rows).ceil();
    return [
      for (var at = 0; at < presets.length; at += places)
        presets.sublist(at, math.min(at + places, presets.length)),
    ];
  }

  @override
  bool operator ==(Object other) =>
      other is ValueDial &&
      other.kind == kind &&
      other.title == title &&
      other.value == value &&
      other.min == min &&
      other.max == max &&
      listEquals(other.presets, presets);

  @override
  int get hashCode =>
      Object.hash(kind, title, value, min, max, Object.hashAll(presets));

  @override
  String toString() => 'ValueDial(${textOf(value)} of $min to $max)';
}

/// How large a dial is drawn on a device, in dp.
@immutable
final class DialMetrics {
  const DialMetrics._({
    required this.width,
    required this.press,
    required this.presetHeight,
    required this.isPopover,
  });

  factory DialMetrics.of(DeviceClass device) => switch (device) {
    DeviceClass.phone => const DialMetrics._(
      width: 340,
      press: 48,
      presetHeight: 32,
      isPopover: false,
    ),
    DeviceClass.tablet => const DialMetrics._(
      width: 392,
      press: 48,
      presetHeight: 32,
      isPopover: true,
    ),
    DeviceClass.desktop => const DialMetrics._(
      width: 392,
      press: 32,
      presetHeight: 32,
      isPopover: true,
    ),
    DeviceClass.tv => const DialMetrics._(
      width: 480,
      press: 28,
      presetHeight: 28,
      isPopover: false,
    ),
  };

  /// As wide as the dial is where the window is wide enough.
  final double width;

  /// What a finger, a mouse or a remote needs for one preset, each way.
  final double press;

  /// How high the preset's pill is, in the middle of that.
  final double presetHeight;

  /// Whether it stands over its button and leaves the film as bright as it is,
  /// or in the middle of the picture.
  final bool isPopover;
}

/// A dial that somebody turns: what it shows, and what the engine is asked.
///
/// The value moves at once. The engine gets one call at a time, and after it the
/// newest value alone, so that a drag or a held button never leaves a queue of
/// calls behind it. Once the engine has taken the last one the dial says what
/// the engine says, whoever changes that.
final class DialControl extends ChangeNotifier {
  /// [dial] is the value in force and what can be chosen just now, or null when
  /// there is nothing left to choose. [set] asks the engine.
  DialControl({
    required ValueListenable<ValueDial?> dial,
    required Future<void> Function(int value) set,
  }) : _source = dial,
       _set = set,
       _last = dial.value {
    dial.addListener(_heard);
  }

  final ValueListenable<ValueDial?> _source;
  final Future<void> Function(int value) _set;

  /// The last one there was, for the moment in which a dial that lost its use
  /// goes.
  ValueDial? _last;

  /// What was set here and the engine hasn't confirmed.
  int? _own;

  /// What waits for the call that runs.
  int? _waiting;
  bool _asking = false;
  Timer? _patience;
  bool _disposed = false;

  /// How long the engine has to say what it was set to.
  static const Duration _confirmed = Duration(milliseconds: 500);

  /// Whether there is anything to choose.
  bool get usable => _source.value != null;

  /// What to show, or null before there was anything.
  ValueDial? get dial => switch (_own) {
    final own? => _last?.at(own),
    null => _last,
  };

  void _heard() {
    if (_source.value case final now?) {
      _last = now;
      if (!_asking && _own == now.value) _letGo();
    }
    notifyListeners();
  }

  /// Takes one step, and says whether there was one to take.
  bool step(int direction) {
    final to = dial?.next(direction);
    if (to == null || !usable) return false;
    set(to);
    return true;
  }

  void set(int value) {
    if (_disposed || !usable || value == dial?.value) return;
    _patience?.cancel();
    _own = value;
    _waiting = value;
    notifyListeners();
    if (!_asking) unawaited(_ask());
  }

  Future<void> _ask() async {
    _asking = true;
    var taken = true;
    while (_waiting != null && !_disposed) {
      final value = _waiting!;
      _waiting = null;
      try {
        await _set(value);
        taken = true;
      } on Object {
        // The engine keeps the value it has, and so does the dial.
        taken = false;
      }
    }
    _asking = false;
    if (_disposed) return;
    if (!taken || _own == _last?.value) {
      _letGo();
      notifyListeners();
    } else {
      _patience = Timer(_confirmed, () {
        _letGo();
        notifyListeners();
      });
    }
  }

  void _letGo() {
    _patience?.cancel();
    _own = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _patience?.cancel();
    _source.removeListener(_heard);
    super.dispose();
  }
}
