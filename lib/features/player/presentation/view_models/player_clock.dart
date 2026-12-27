import 'dart:ui' show TextDirection;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:nightfall/nightfall.dart' show DeviceClass;

import '../../../../l10n/generated/app_localizations.dart';
import 'player_stops.dart';

/// What the clock beside the player's buttons says: a [FilmClock] or a
/// [LiveClock].
@immutable
sealed class PlayerClock {
  const PlayerClock();

  /// How it is written in every language. In a right-to-left line
  /// "31:04 / 52:10" would stand as "52:10 / 31:04".
  static const TextDirection direction = TextDirection.ltr;

  /// The widest it gets while this film or channel plays. The room beside the
  /// buttons is measured with it, so they stand still while it counts.
  String get widest;

  /// The same where the bar is too narrow for all of it: of the time alone,
  /// without the film's length, or of the LIVE badge alone.
  String get widestShort;

  /// The stop it is for the focus, when it can be pressed on [device].
  PlayerStop? stopOn(DeviceClass device);

  List<Object?> get _fields;

  @override
  bool operator ==(Object other) =>
      other is PlayerClock &&
      other.runtimeType == runtimeType &&
      listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hashAll(_fields);
}

/// "31:04 / 52:10", or with what is left "-21:06 / 52:10". A tap or a click
/// goes from one to the other.
final class FilmClock extends PlayerClock {
  /// [length] is zero until it is known. Then there is nothing to count down
  /// from, so [remaining] waits.
  factory FilmClock({
    required Duration position,
    required Duration length,
    bool remaining = false,
  }) {
    if (length <= Duration.zero) {
      // The room of a time with hours from the start, so that the bar doesn't
      // change as the first is over.
      final widest = position.inHours < 10 ? '0:00:00' : '00:00:00';
      return FilmClock._(
        time: clockText(position),
        total: '--:--',
        widest: '$widest / --:--',
        widestShort: widest,
      );
    }
    // An engine may report a place a little outside the film.
    final place = position.isNegative
        ? Duration.zero
        : (position > length ? length : position);
    final total = clockText(length);
    return FilmClock._(
      time: remaining ? '-${clockText(length - place)}' : clockText(place),
      total: total,
      widest: '-$total / $total',
      widestShort: '-$total',
    );
  }

  const FilmClock._({
    required this.time,
    required this.total,
    required this.widest,
    required this.widestShort,
  });

  /// Where the film is, or what is left of it with a minus before it.
  final String time;

  /// How long the film is, "--:--" until that is known.
  final String total;

  String get text => '$time / $total';

  @override
  final String widest;
  @override
  final String widestShort;

  /// None on a TV, where the setting decides alone.
  @override
  PlayerStop? stopOn(DeviceClass device) =>
      device == DeviceClass.tv || total == '--:--' ? null : PlayerStop.clock;

  @override
  List<Object?> get _fields => [time, total, widest];
}

/// LIVE: red while the viewer is at the live edge, grey behind it, with
/// "−0:42" beside it.
final class LiveClock extends PlayerClock {
  /// [behind] is null at the edge: whether a place still counts as live is for
  /// the caller to say. [window] is how far one can go back, null when one
  /// can't.
  LiveClock({
    Duration? behind,
    Duration? window,
    required AppLocalizations l10n,
  }) : behind = behind == null ? null : behindText(behind),
       spoken = behind == null
           ? null
           : l10n.playerBehindLive(clockText(behind)),
       live = l10n.live,
       goLive = window == null ? null : l10n.playerGoLive,
       widest = window == null ? '' : behindText(window);

  /// How far behind live: "−0:42".
  final String? behind;

  /// The same for a screen reader: "0:42 behind live".
  final String? spoken;

  /// What stands on the badge.
  final String live;

  /// What a press on the badge does: "Go to live". Null without a window, when
  /// it only says something.
  final String? goLive;

  /// Red, not grey.
  bool get atEdge => behind == null;

  /// Of [behind] alone: the badge is measured beside it.
  @override
  final String widest;
  @override
  String get widestShort => '';

  @override
  PlayerStop? stopOn(DeviceClass device) =>
      goLive == null ? null : PlayerStop.goLive;

  @override
  List<Object?> get _fields => [behind, spoken, live, goLive, widest];
}

/// How far behind live, as the clock and the seek bar write it: "−0:42".
String behindText(Duration time) => '−${clockText(time)}';

/// The same for a screen reader: "1 hour 31 minutes 4 seconds". It would read
/// "31:04" as a time of day, or as two numbers.
String spokenTime(Duration time, AppLocalizations l10n) {
  final seconds = time.isNegative ? 0 : time.inSeconds;
  final (hours, minutes, rest) = (
    seconds ~/ 3600,
    seconds ~/ 60 % 60,
    seconds % 60,
  );
  return [
    if (hours > 0) l10n.playerSpokenHours(hours),
    if (minutes > 0) l10n.playerSpokenMinutes(minutes),
    if (rest > 0 || seconds == 0) l10n.playerSpokenSeconds(rest),
  ].join(' ');
}

/// "31:04", with hours when there are any "1:31:04". Whole seconds; the one that
/// runs isn't counted.
String clockText(Duration time) {
  final seconds = time.isNegative ? 0 : time.inSeconds;
  String two(int value) => value.toString().padLeft(2, '0');
  final minutes = seconds ~/ 60 % 60;
  return seconds < 3600
      ? '$minutes:${two(seconds % 60)}'
      : '${seconds ~/ 3600}:${two(minutes)}:${two(seconds % 60)}';
}
