import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show VideoFit;

/// What a key or a gesture has just changed, as the player tells it over the
/// film.
@immutable
sealed class PlayerSaid {
  const PlayerSaid();

  Object? get _what;

  @override
  bool operator ==(Object other) =>
      other is PlayerSaid &&
      other.runtimeType == runtimeType &&
      other._what == _what;

  @override
  int get hashCode => Object.hash(runtimeType, _what);

  @override
  String toString() => '$runtimeType($_what)';
}

/// The steps of a seek so far, back when negative.
final class SaidSeek extends PlayerSaid {
  const SaidSeek(this.sum);

  final Duration sum;

  @override
  Object? get _what => sum;
}

/// A finger that goes sideways: how far from where the film is, and the place it
/// would go to, 0 to 1 on the seek bar.
final class SaidSwipe extends PlayerSaid {
  const SaidSwipe(this.by, this.place);

  final Duration by;
  final double place;

  @override
  Object? get _what => (by, place);
}

/// The volume in percent. [held] at 100 %: a swipe that would go on into the
/// boost has to start again.
final class SaidVolume extends PlayerSaid {
  const SaidVolume(this.level, {this.held = false});

  final int level;
  final bool held;

  @override
  Object? get _what => (level, held);
}

/// The brightness, 0 to 1.
final class SaidBrightness extends PlayerSaid {
  const SaidBrightness(this.level);

  final double level;

  @override
  Object? get _what => level;
}

/// The speed the film plays at. [held]: until what holds it is let go.
final class SaidRate extends PlayerSaid {
  const SaidRate(this.rate, {this.held = false});

  final double rate;
  final bool held;

  @override
  Object? get _what => (rate, held);
}

/// How the picture fills the window now.
final class SaidFit extends PlayerSaid {
  const SaidFit(this.fit);

  final VideoFit fit;

  @override
  Object? get _what => fit;
}

/// How much later the subtitles come, earlier when negative.
final class SaidSubtitleDelay extends PlayerSaid {
  const SaidSubtitleDelay(this.delay);

  final Duration delay;

  @override
  Object? get _what => delay;
}

/// The track that is on now, by its name. Null: none, for subtitles.
final class SaidTrack extends PlayerSaid {
  const SaidTrack(this.name, {required this.audio});

  final String? name;
  final bool audio;

  @override
  Object? get _what => (name, audio);
}

/// The one thing the player says at a time: the next takes its place.
final class PlayerReadout extends ValueNotifier<PlayerSaid?> {
  PlayerReadout() : super(null);

  /// How long it stays after the last key or movement.
  static const stays = Duration(milliseconds: 900);

  Timer? _end;
  bool _disposed = false;

  /// Whether the last one went because its time was over. It is still so then;
  /// one that was taken back isn't.
  bool get hasPassed => _hasPassed;
  bool _hasPassed = false;

  /// Shows [said] for as long as it [stays]. [going] is for what goes on, as a
  /// finger that is still down: until the next one, [end] or [clear].
  void say(PlayerSaid said, {bool going = false}) {
    if (_disposed) return;
    _end?.cancel();
    _end = going ? null : Timer(stays, _pass);
    value = said;
  }

  /// What went on is over: it stays as long as anything else.
  void end() {
    if (value case final said?) say(said);
  }

  void _pass() {
    _hasPassed = true;
    value = null;
  }

  /// Takes back what it says.
  void clear() {
    if (_disposed) return;
    _end?.cancel();
    _hasPassed = false;
    value = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _end?.cancel();
    super.dispose();
  }
}
