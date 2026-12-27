import 'package:flutter/foundation.dart';
import 'package:sky_core/sky_core.dart' show StreamResult;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show UnplayableReason;

import '../domain/clear_key.dart' show DrmObstacle;
import '../domain/source_check.dart' show kGoneStatuses;
import '../domain/stream_resolver.dart' show StreamResolutionException;
import 'panel_data.dart' show PlayerPanelTab;

/// Something the player says about what it is doing: the status line, up until
/// it is over, or a toast.
///
/// Named here and put into words at the view (`describePlayerNotice`), so what
/// reports it needs no localizations.
@immutable
sealed class PlayerNotice {
  const PlayerNotice();

  /// Whether it is a toast, which passes by itself.
  bool get transient => false;

  @override
  bool operator ==(Object other) => other.runtimeType == runtimeType;

  @override
  int get hashCode => runtimeType.hashCode;
}

/// Recovery is getting the source back over the picture it held.
final class ReconnectingNotice extends PlayerNotice {
  const ReconnectingNotice();
}

/// Recovery waits for the device to be online again.
final class WaitingForNetworkNotice extends PlayerNotice {
  const WaitingForNetworkNotice();
}

/// Recovery waits for the person to sign in to the Wi-Fi: until then nothing
/// loads.
final class SignInNotice extends PlayerNotice {
  const SignInNotice();
}

/// Neither the page of that sign-in nor the settings of the Wi-Fi opened.
final class SignInNotOpenedNotice extends PlayerNotice {
  const SignInNotOpenedNotice();

  @override
  bool get transient => true;
}

/// A torrent has to be prepared and seeded before anything can open it.
final class PreparingTorrentNotice extends PlayerNotice {
  const PreparingTorrentNotice();
}

/// The source the viewer picked would not play, and the one before it is back.
final class SourceRestoredNotice extends PlayerNotice {
  const SourceRestoredNotice();

  @override
  bool get transient => true;
}

/// The torrent server can't stream the file the viewer picked yet.
final class TorrentFileNotReadyNotice extends PlayerNotice {
  const TorrentFileNotReadyNotice();

  @override
  bool get transient => true;
}

/// The device can't keep up with the picture.
final class TooHeavyNotice extends PlayerNotice {
  const TooHeavyNotice(this.lighterIn);

  /// The tab of the options panel with something lighter, or null where there is
  /// nothing.
  final PlayerPanelTab? lighterIn;

  @override
  bool get transient => true;

  @override
  bool operator ==(Object other) =>
      other is TooHeavyNotice && other.lighterIn == lighterIn;

  @override
  int get hashCode => Object.hash(runtimeType, lighterIn);
}

/// The device can't keep up with the picture, so automatic quality went down.
final class LighterQualityNotice extends PlayerNotice {
  const LighterQualityNotice(this.height, {required this.tooHeavy});

  /// How many lines the picture has now, and how many it had before.
  final int height;
  final int tooHeavy;

  @override
  bool get transient => true;

  @override
  bool operator ==(Object other) =>
      other is LighterQualityNotice &&
      other.height == height &&
      other.tooHeavy == tooHeavy;

  @override
  int get hashCode => Object.hash(runtimeType, height, tooHeavy);
}

/// The source came too slowly, so the film goes on in one with a smaller picture.
final class SlowQualityNotice extends PlayerNotice {
  const SlowQualityNotice(this.height, {required this.tooMuch});

  /// How many lines the picture has now, and how many it had before.
  final int height;
  final int tooMuch;

  @override
  bool get transient => true;

  @override
  bool operator ==(Object other) =>
      other is SlowQualityNotice &&
      other.height == height &&
      other.tooMuch == tooMuch;

  @override
  int get hashCode => Object.hash(runtimeType, height, tooMuch);
}

/// The source [before] came too slowly, so the film goes on in [source], with a
/// picture that is no smaller.
final class SlowSourceChangedNotice extends PlayerNotice {
  const SlowSourceChangedNotice(this.source, {required this.before});

  final StreamResult source;
  final StreamResult before;

  @override
  bool get transient => true;

  @override
  bool operator ==(Object other) =>
      other is SlowSourceChangedNotice &&
      other.source == source &&
      other.before == before;

  @override
  int get hashCode => Object.hash(runtimeType, source, before);
}

/// The source that the viewer picked comes too slowly, or nothing better is known
/// by itself: they are told where the others are.
final class SlowSourceNotice extends PlayerNotice {
  const SlowSourceNotice(this.othersIn);

  /// The tab of the options panel with the others.
  final PlayerPanelTab othersIn;

  @override
  bool get transient => true;

  @override
  bool operator ==(Object other) =>
      other is SlowSourceNotice && other.othersIn == othersIn;

  @override
  int get hashCode => Object.hash(runtimeType, othersIn);
}

/// The server of the source that plays sends its file only from the start: the
/// viewer's jump leads nowhere, or the film couldn't go on where it was left.
final class PlaysFromStartOnlyNotice extends PlayerNotice {
  const PlaysFromStartOnlyNotice();

  @override
  bool get transient => true;
}

/// The server doesn't have about a minute of the film, and nothing else does: it
/// goes on behind that.
final class MinuteMissingNotice extends PlayerNotice {
  const MinuteMissingNotice();

  @override
  bool get transient => true;
}

/// The subtitles the viewer picked can't be had: their file is gone, or its
/// server doesn't answer. What was on before is on again.
final class SubtitlesNotLoadedNotice extends PlayerNotice {
  const SubtitlesNotLoadedNotice();

  @override
  bool get transient => true;
}

/// The device can't decode the audio track the viewer picked. The one before is
/// on again.
final class AudioNotPlayableNotice extends PlayerNotice {
  const AudioNotPlayableNotice();

  @override
  bool get transient => true;
}

/// Why a source, or the whole title, would not play.
///
/// Named here and put into words at the view (`describePlayerFailure`), as a
/// [PlayerNotice] is.
@immutable
sealed class PlayerFailure {
  const PlayerFailure();

  /// What the QoE log calls it: English on every device, so two logs can be
  /// compared. Never what the viewer reads.
  String get code;

  /// What tells two failures of one kind apart.
  List<Object?> get _fields => const <Object?>[];

  @override
  bool operator ==(Object other) =>
      other is PlayerFailure &&
      other.runtimeType == runtimeType &&
      listEquals(other._fields, _fields);

  @override
  int get hashCode => Object.hash(runtimeType, Object.hashAll(_fields));
}

/// The source is encrypted, and nothing here can decrypt it. [forTheLog] are the
/// engine's words, where it was the engine that found that out.
final class DrmBlockedFailure extends PlayerFailure {
  const DrmBlockedFailure(this.obstacle, [this.forTheLog = '']);

  final DrmObstacle obstacle;
  final String forTheLog;

  @override
  String get code => forTheLog == '' ? 'DRM' : 'DRM: $forTheLog';

  @override
  List<Object?> get _fields => <Object?>[obstacle, forTheLog];
}

/// The torrent server gave no address for the torrent.
final class TorrentNotPreparedFailure extends PlayerFailure {
  const TorrentNotPreparedFailure();

  @override
  String get code => 'torrent could not be prepared';
}

/// The source's address is none a player can open.
final class NoPlayableAddressFailure extends PlayerFailure {
  const NoPlayableAddressFailure();

  @override
  String get code => 'source has no playable address';
}

/// The check of a source that was opening got no answer from its server.
final class NoAnswerFailure extends PlayerFailure {
  const NoAnswerFailure();

  @override
  String get code => 'no answer from the link';
}

/// The source opened, and no picture ever came.
final class NeverStartedFailure extends PlayerFailure {
  const NeverStartedFailure();

  @override
  String get code => 'the source never started';
}

/// The source stopped delivering: a stall that nothing ended.
final class StoppedRespondingFailure extends PlayerFailure {
  const StoppedRespondingFailure();

  @override
  String get code => 'the source stopped responding';
}

/// Playback had stalled when the network came back: its connection is gone.
final class NetworkDroppedFailure extends PlayerFailure {
  const NetworkDroppedFailure();

  @override
  String get code => 'the network dropped';
}

/// A live feed ended. A feed has no end, so its stream dropped.
final class LiveFeedDroppedFailure extends PlayerFailure {
  const LiveFeedDroppedFailure();

  @override
  String get code => 'live feed dropped repeatedly';
}

/// The media ended before it had shown a picture.
final class EndedBeforePlayingFailure extends PlayerFailure {
  const EndedBeforePlayingFailure();

  @override
  String get code => 'stream ended before it played';
}

/// The media ended short of its own length, as a truncated download does.
final class EndedEarlyFailure extends PlayerFailure {
  const EndedEarlyFailure([String? message])
    : forTheLog = message == '' ? null : message;

  /// The engine's words, where it says so by an error. Nobody is shown them.
  final String? forTheLog;

  @override
  String get code => forTheLog ?? 'stream ended before its duration';

  @override
  List<Object?> get _fields => <Object?>[forTheLog];
}

/// The engine reported an error, in its own words where it had any.
final class EngineErrorFailure extends PlayerFailure {
  const EngineErrorFailure(String? description)
    : description = description == '' ? null : description,
      forTheLog = null;

  /// An error of an engine of the port. Its [message] is a developer's text, in
  /// English: the viewer gets the app's own.
  const EngineErrorFailure.ofThePort(String message)
    : description = null,
      forTheLog = message == '' ? null : message;

  /// The engine's words, shown as they are. Null when it gave none, or empty
  /// ones.
  final String? description;

  /// The engine's words that nobody is shown.
  final String? forTheLog;

  @override
  String get code => description ?? forTheLog ?? 'playback error';

  @override
  List<Object?> get _fields => <Object?>[description, forTheLog];
}

/// The engine playing can't play this kind of source at all.
final class UnsupportedByEngineFailure extends PlayerFailure {
  const UnsupportedByEngineFailure(this.reason);

  final UnplayableReason reason;

  @override
  String get code => 'unsupported: ${reason.name}';

  @override
  List<Object?> get _fields => <Object?>[reason];
}

/// Nothing on this device could decode the picture or the sound: an old AVI on
/// a phone, or a film that is too much for its decoder. [forTheLog] are the
/// engine's words.
final class UndecodableFailure extends PlayerFailure {
  const UndecodableFailure(this.forTheLog);

  final String forTheLog;

  @override
  String get code =>
      forTheLog == '' ? 'not decodable' : 'not decodable: $forTheLog';

  @override
  List<Object?> get _fields => <Object?>[forTheLog];
}

/// The engine found nothing it can play in the source: `rtmp` on a player that
/// has only `http`, a format it has no reader for. Or the check found none, but a
/// web page or an archive. [forTheLog] are their words.
final class UnsupportedSourceFailure extends PlayerFailure {
  const UnsupportedSourceFailure(this.forTheLog);

  final String forTheLog;

  @override
  String get code =>
      forTheLog == '' ? 'unsupported' : 'unsupported: $forTheLog';

  @override
  List<Object?> get _fields => <Object?>[forTheLog];
}

/// Nobody can trust the certificate that the source's server shows. Where that is
/// so of every one, the device's clock is wrong, or its network wants a login.
final class NotSafeFailure extends PlayerFailure {
  const NotSafeFailure();

  @override
  String get code => 'certificate not trusted';
}

/// The server has the link no more, or gives it to nobody: it has run out, or it
/// was dead from the start. [forTheLog] are the engine's words.
///
/// [notRenewed] is for one that ran out, and whoever gave it was asked for a new
/// one in vain.
final class LinkGoneFailure extends PlayerFailure {
  const LinkGoneFailure(this.forTheLog, {this.notRenewed = false});

  /// Whether a server that answers with [status] says so.
  static bool saidBy(int? status) => kGoneStatuses.contains(status);

  final String forTheLog;
  final bool notRenewed;

  @override
  String get code {
    final gone = notRenewed ? 'link gone, no new one' : 'link gone';
    return forTheLog == '' ? gone : '$gone: $forTheLog';
  }

  @override
  List<Object?> get _fields => <Object?>[forTheLog, notRenewed];
}

/// The dead end: none of the title's [total] sources would play. [reason] is
/// why the last one was given up on, where there is one to name.
final class NoSourcesPlayableFailure extends PlayerFailure {
  const NoSourcesPlayableFailure(this.total, {this.reason});

  final int total;
  final PlayerFailure? reason;

  @override
  String get code {
    final sources = total == 1
        ? 'The only source would not play'
        : 'None of the $total sources would play';
    return reason == null ? '$sources.' : '$sources – ${reason!.code}';
  }

  @override
  List<Object?> get _fields => <Object?>[total, reason];
}

/// The title's sources could not be found.
final class ResolutionFailure extends PlayerFailure {
  const ResolutionFailure(this.error);

  final StreamResolutionException error;

  @override
  String get code => error.message;

  // The exception itself compares by identity.
  @override
  List<Object?> get _fields => <Object?>[
    error.failure,
    error.problem,
    error.detail,
  ];
}

/// Something threw on the way to the first source.
final class UnexpectedFailure extends PlayerFailure {
  const UnexpectedFailure(this.error);

  final Object error;

  @override
  String get code => 'Playback failed: $error';

  @override
  List<Object?> get _fields => <Object?>[error];
}
