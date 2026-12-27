import 'dart:math' as math;

import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter/painting.dart' show Rect, TextDirection;
import 'package:nightfall/nightfall.dart' show tvPx;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show PlaybackStats;

import '../../../../common/l10n/own_direction.dart';
import '../../../../l10n/generated/app_localizations.dart';
import '../../domain/playback_value.dart';
import 'player_metrics.dart';

/// A line of the stats overlay: what it is about, and what the engine says.
typedef PlayerStat = ({String label, String value});

/// The numbers of the film that plays, for whoever looks for the reason why it
/// stutters.
///
/// The labels are in the viewer's language. The values are what engines write,
/// so they read left to right in every language.
@immutable
final class PlayerStatsModel {
  const PlayerStatsModel(this.lines);

  /// What the overlay says of [stats]. A number that the engine doesn't know has
  /// no line, and what only this engine tells comes last, under its own names.
  ///
  /// [framesPerSecond] is what has been drawn, as [FrameRate] measures it.
  factory PlayerStatsModel.of(
    PlaybackStats stats,
    PlaybackValue value,
    AppLocalizations l10n, {
    double? framesPerSecond,
  }) {
    final size = value.videoSize;
    final ahead = switch (value.buffered) {
      final end? when end > value.position => end - value.position,
      final _? => Duration.zero,
      null => null,
    };
    PlayerStat? line(String label, List<String?> parts) {
      final said = [
        for (final part in parts.nonNulls)
          // A line that is too long breaks between two of them, and not
          // between a number and its unit.
          // And an Arabic word among them keeps to itself, or the number behind
          // it would stand before it.
          if (part.isNotEmpty)
            keptInOwnDirection(
              part.replaceAll(' ', '\u00A0'),
              page: TextDirection.ltr,
            ),
      ].join(' · ');
      return said.isEmpty ? null : (label: label, value: said);
    }

    return PlayerStatsModel([
      ?line(l10n.playerStatsEngine, [stats.route]),
      ?line(l10n.playerStatsPicture, [
        if (size != null && !size.isEmpty)
          '${size.width.round()} × ${size.height.round()}',
        if (framesPerSecond != null) '${framesPerSecond.round()} fps',
      ]),
      ?line(l10n.playerStatsVideo, [
        stats.videoDecoder,
        switch (stats.hardwareVideo) {
          true => l10n.playerStatsHardware,
          false => l10n.playerStatsSoftware,
          null => null,
        },
        _bitrate(stats.videoBitrate),
      ]),
      ?line(l10n.audio, [stats.audioDecoder, _bitrate(stats.audioBitrate)]),
      ?line(l10n.playerStatsBuffer, [
        if (ahead != null) '${ahead.inSeconds} s',
        if (stats.bufferedBytes case final bytes?)
          '${(bytes / _mebibyte).round()} MB',
      ]),
      (label: l10n.playerStatsDropped, value: '${stats.droppedFrames}'),
      for (final MapEntry(key: name, value: said) in stats.extra.entries)
        if (said.isNotEmpty) (label: name, value: said),
    ]);
  }

  static const _mebibyte = 1 << 20;

  static String? _bitrate(int? bitsPerSecond) => switch (bitsPerSecond) {
    null || <= 0 => null,
    < 1000000 => '${(bitsPerSecond / 1000).round()} kbit/s',
    _ => '${(bitsPerSecond / 1000000).toStringAsFixed(1)} Mbit/s',
  };

  final List<PlayerStat> lines;

  @override
  bool operator ==(Object other) =>
      other is PlayerStatsModel && listEquals(other.lines, lines);

  @override
  int get hashCode => Object.hashAll(lines);
}

/// How many pictures reach the screen in a second, from what the engine has
/// counted: over the last few seconds, so that one look a moment late doesn't
/// make the number jump.
final class FrameRate {
  static const _over = Duration(seconds: 5);

  final List<({int micros, int frames})> _looks = [];

  /// The rate once the engine has counted [frames] at [micros]. Null while
  /// nothing can be said: at the first look, when the engine doesn't count, and
  /// while the film stands ([moving] false).
  double? add(int? frames, {required int micros, required bool moving}) {
    if (frames == null || !moving) {
      _looks.clear();
      return null;
    }
    // Another film, which is counted anew.
    if (_looks.isNotEmpty && frames < _looks.last.frames) _looks.clear();
    _looks.add((micros: micros, frames: frames));
    while (micros - _looks.first.micros > _over.inMicroseconds) {
      _looks.removeAt(0);
    }
    final first = _looks.first;
    final passed = micros - first.micros;
    return passed <= 0 ? null : (frames - first.frames) * 1e6 / passed;
  }
}

/// What the stats overlay has of its own in the player's look.
extension PlayerStatsMetrics on PlayerMetrics {
  /// How wide it gets.
  double get statsOverlayWidth => device == DeviceClass.tv ? tvPx(760) : 380;

  /// Where it stands at most: below the title and above the seek bar, whether
  /// they are up or not.
  Rect get statsOverlayRoom {
    final top = pillTop(titleUp: true);
    return Rect.fromLTRB(
      side,
      top,
      window.width - side,
      math.max(top, seekTarget.top - 8),
    );
  }
}
