import 'package:flutter/foundation.dart' show immutable, listEquals;
import 'package:flutter/widgets.dart' show IconData;
import 'package:material_ui/material_ui.dart' show Icons;

import '../../../../l10n/generated/app_localizations.dart';
import '../../application/player_notice.dart';
import '../input/player_readout.dart';
import 'figure.dart';
import 'player_bar.dart' show speedText, videoFitName;
import 'player_messages.dart' show describePlayerNotice;
import 'player_seek_bar.dart';

/// How the player draws what it has just said ([PlayerSaid]), in the app's own
/// window and in mpv's alike.
@immutable
sealed class SaidLook {
  const SaidLook(this.spoken);

  /// What a screen reader says.
  final String spoken;

  /// [bars]: whether the player's controls are up, or the seek bar alone. Then a
  /// finger that goes sideways is told by the seek bar. [maxVolume] is the top of
  /// the volume, in percent.
  static List<SaidLook> of(
    PlayerSaid said, {
    required AppLocalizations l10n,
    required SeekBarModel seekBar,
    required int maxVolume,
    required bool bars,
  }) {
    String named(String name, String state) =>
        l10n.playerNameAndState(name, state);
    switch (said) {
      case SaidSeek(:final sum):
        final seconds = sum.inSeconds.abs();
        return [
          SaidDisc(
            sum.isNegative
                ? l10n.playerRewindSeconds(seconds)
                : l10n.playerForwardSeconds(seconds),
            forward: !sum.isNegative,
            text: figure('${seconds}s', l10n),
          ),
        ];
      case SaidSwipe(:final by, :final place):
        if (bars) return const [];
        return [
          SaidPill(
            by.isNegative
                ? Icons.fast_rewind_outlined
                : Icons.fast_forward_outlined,
            figure(
              '${_signed(by.inSeconds, 's')} '
              '(${seekBar.labelAt(place, l10n)})',
              l10n,
            ),
          ),
        ];
      case SaidVolume(:final level, :final held):
        return [
          SaidRail(
            named(l10n.volume, '$level%'),
            left: true,
            level: level / maxVolume,
            boostFrom: maxVolume > 100 ? 100 / maxVolume : 1,
            glyph: level == 0
                ? Icons.volume_off_outlined
                : level < 67
                ? Icons.volume_down_outlined
                : Icons.volume_up_outlined,
            text: figure('$level%', l10n),
          ),
          if (held) SaidPill(Icons.swipe_up_outlined, l10n.swipeAgainToBoost),
        ];
      case SaidBrightness(:final level):
        final percent = '${(level * 100).round()}%';
        return [
          SaidRail(
            named(l10n.brightness, percent),
            left: false,
            level: level,
            glyph: level < 0.33
                ? Icons.brightness_5_outlined
                : level < 0.67
                ? Icons.brightness_6_outlined
                : Icons.brightness_7_outlined,
            text: figure(percent, l10n),
          ),
        ];
      case SaidRate(:final rate):
        return [SaidPill(Icons.speed_outlined, figure(speedText(rate), l10n))];
      case SaidFit(:final fit):
        return [SaidPill(Icons.aspect_ratio_outlined, videoFitName(fit, l10n))];
      case SaidSubtitleDelay(:final delay):
        return [
          SaidPill(
            Icons.subtitles_outlined,
            named(
              l10n.subtitleDelay,
              figure(_signed(delay.inMilliseconds, ' ms'), l10n),
            ),
          ),
        ];
      case SaidTrack(:final name, :final audio):
        return [
          SaidPill(
            audio ? Icons.audiotrack_outlined : Icons.subtitles_outlined,
            named(audio ? l10n.audio : l10n.subtitles, name ?? l10n.off),
          ),
        ];
    }
  }

  static String _signed(int number, String unit) => switch (number) {
    > 0 => '+$number$unit',
    < 0 => '−${-number}$unit',
    _ => '0$unit',
  };

  List<Object?> get _fields;

  @override
  bool operator ==(Object other) =>
      other is SaidLook &&
      other.runtimeType == runtimeType &&
      listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hash(runtimeType, Object.hashAll(_fields));

  @override
  String toString() => '$runtimeType$_fields';
}

/// A glyph and a few words at the top of the picture, where neither the
/// subtitles are nor a finger that is still down on it.
final class SaidPill extends SaidLook {
  const SaidPill(this.glyph, this.text) : super(text);

  /// What the film waits for: it stands until that is over, and gives way to any
  /// other pill.
  SaidPill.notice(PlayerNotice notice, AppLocalizations l10n)
    : this(switch (notice) {
        ReconnectingNotice() => Icons.sync_outlined,
        WaitingForNetworkNotice() => Icons.wifi_off_outlined,
        SignInNotice() => Icons.wifi_outlined,
        PreparingTorrentNotice() => Icons.downloading_outlined,
        SignInNotOpenedNotice() ||
        SourceRestoredNotice() ||
        TorrentFileNotReadyNotice() ||
        TooHeavyNotice() ||
        LighterQualityNotice() ||
        SlowQualityNotice() ||
        SlowSourceChangedNotice() ||
        SlowSourceNotice() ||
        PlaysFromStartOnlyNotice() ||
        MinuteMissingNotice() ||
        SubtitlesNotLoadedNotice() ||
        AudioNotPlayableNotice() => Icons.info_outline,
      }, describePlayerNotice(l10n, notice));

  final IconData glyph;
  final String text;

  @override
  List<Object?> get _fields => [glyph, text];
}

/// The steps of a seek so far, on the side of the picture the film goes to, in
/// every language.
final class SaidDisc extends SaidLook {
  const SaidDisc(super.spoken, {required this.forward, required this.text});

  final bool forward;
  final String text;

  @override
  List<Object?> get _fields => [spoken, forward, text];
}

/// The volume at the left or the brightness at the right, whichever half a
/// finger is on: one learns where to look once.
final class SaidRail extends SaidLook {
  const SaidRail(
    super.spoken, {
    required this.left,
    required this.level,
    required this.glyph,
    required this.text,
    this.boostFrom = 1,
  });

  final bool left;

  /// How much of the line is filled, 0 to 1, and from where on that is the
  /// boost's.
  final double level;
  final double boostFrom;
  final IconData glyph;
  final String text;

  @override
  List<Object?> get _fields => [spoken, left, level, boostFrom, glyph, text];
}
