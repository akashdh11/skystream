/// What the player's screen shows, as its session says it.
library;

import 'package:flutter/foundation.dart';
import 'package:sky_core/sky_core.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart'
    show EngineCapabilities, VideoFit;

import '../../../core/models/torrent_status.dart';
import '../../skip/skip.dart' show SkipSegment;
import '../data/player_platform_service.dart' show PlayerFormFactor;
import '../domain/playback_progress.dart' show ResumePoint;
import '../domain/stream_resolver.dart' show ProbeOutcome;
import '../domain/torrent_files.dart' show TorrentFile;
import 'player_capabilities.dart';
import 'player_notice.dart';

/// How far a session has come.
enum PlayerStage {
  /// It gets links, checks them and chooses one.
  resolving,

  /// An engine has a source, whether its picture is up yet or not.
  playing,

  /// Nothing played, and nothing is being tried.
  failed,
}

/// What the media stopping means, once the episode list has been consulted.
enum EndedKind {
  /// Nothing follows at all: a film, or the last episode of a series.
  finished,

  /// An episode is over and what follows it isn't known: the series goes on
  /// after the last one listed, or the list doesn't have this one. So it is the
  /// episode that is finished, and not the series.
  episodeFinished,

  /// An episode follows, but the viewer pressed Cancel on the up-next card.
  ///
  /// The refusal is honoured: playback does not auto-advance, so the ended
  /// card carries Next as its primary action instead.
  declinedNext,
}

/// The sources there are and how each is doing: what is on screen until there
/// is a picture.
///
/// [probes], [failedRows], [failures], [playedRows] and [currentIndex] all go by
/// a source's place in [sources].
@immutable
class PlayerStartupModel {
  const PlayerStartupModel({
    this.sources = const <StreamResult>[],
    this.probes = const <int, ProbeOutcome>{},
    this.failedRows = const <int>{},
    this.failures = const <int, PlayerFailure>{},
    this.playedRows = const <int>{},
    this.currentIndex,
    this.awaitingFirstOpen = true,
    this.isTorrent = false,
    this.pluginName,
    this.linksAskedAt,
    this.files = const <TorrentFile>[],
  });

  /// As soon as they are known, which is well before one of them opens.
  final List<StreamResult> sources;

  /// How each source checked so far has answered.
  final Map<int, ProbeOutcome> probes;

  /// Rows that would not play, and rows that have shown a picture.
  final Set<int> failedRows;
  final Set<int> playedRows;

  /// Why rows would not play, in the order in which they failed.
  final Map<int, PlayerFailure> failures;

  /// The row being opened, or null when none is. While [awaitingFirstOpen] it
  /// is the row the viewer picked, if they have.
  final int? currentIndex;

  /// Whether nothing has been opened yet out of these [sources].
  final bool awaitingFirstOpen;

  /// Whether the source being opened is a torrent, so that what the torrent
  /// server says is about it.
  final bool isTorrent;

  /// The plugin that is asked for links, by its own name, and when it was. No
  /// name when nobody has to be asked: a file, a direct link, or sources a
  /// sheet has gathered already.
  final String? pluginName;
  final DateTime? linksAskedAt;

  /// The videos of a torrent, while the viewer is asked which of them is to
  /// play.
  final List<TorrentFile> files;

  /// This with other values. One that isn't named stays, so none can be taken
  /// away: the session builds each model whole.
  PlayerStartupModel copyWith({
    List<StreamResult>? sources,
    Map<int, ProbeOutcome>? probes,
    Set<int>? failedRows,
    Map<int, PlayerFailure>? failures,
    Set<int>? playedRows,
    int? currentIndex,
    bool? awaitingFirstOpen,
    bool? isTorrent,
    String? pluginName,
    DateTime? linksAskedAt,
    List<TorrentFile>? files,
  }) => PlayerStartupModel(
    sources: sources ?? this.sources,
    probes: probes ?? this.probes,
    failedRows: failedRows ?? this.failedRows,
    failures: failures ?? this.failures,
    playedRows: playedRows ?? this.playedRows,
    currentIndex: currentIndex ?? this.currentIndex,
    awaitingFirstOpen: awaitingFirstOpen ?? this.awaitingFirstOpen,
    isTorrent: isTorrent ?? this.isTorrent,
    pluginName: pluginName ?? this.pluginName,
    linksAskedAt: linksAskedAt ?? this.linksAskedAt,
    files: files ?? this.files,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlayerStartupModel &&
          listEquals(other.sources, sources) &&
          mapEquals(other.probes, probes) &&
          setEquals(other.failedRows, failedRows) &&
          mapEquals(other.failures, failures) &&
          setEquals(other.playedRows, playedRows) &&
          other.currentIndex == currentIndex &&
          other.awaitingFirstOpen == awaitingFirstOpen &&
          other.isTorrent == isTorrent &&
          other.pluginName == pluginName &&
          other.linksAskedAt == linksAskedAt &&
          listEquals(other.files, files);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(sources),
    Object.hashAllUnordered(probes.keys),
    Object.hashAllUnordered(failedRows),
    Object.hashAllUnordered(playedRows),
    currentIndex,
    awaitingFirstOpen,
    isTorrent,
    pluginName,
    linksAskedAt,
    Object.hashAllUnordered(failures.keys),
    files.length,
  );
}

/// Everything the player's screen draws, but for what moves by itself: the
/// position, how far the buffer reaches, the bars, and the side panel's data
/// each have a listenable of their own.
///
/// Two of them are equal when a screen would draw the same from both, so a
/// screen that listens builds only for a change.
@immutable
class PlayerViewState {
  const PlayerViewState({
    required this.item,
    required this.capabilities,
    this.engine = const EngineCapabilities(name: ''),
    this.stage = PlayerStage.resolving,
    this.notice,
    this.offline = false,
    this.signInWanted = false,
    this.failure,
    this.failReason,
    this.startup = const PlayerStartupModel(),
    this.pictureUp = false,
    this.isLive = false,
    this.skipSegments = const <SkipSegment>[],
    this.upNext,
    this.upNextPasses = 0,
    this.ended,
    this.resumeHint,
    this.otherPlace,
    this.torrentStatus,
    this.torrentFileLabel,
    this.episode,
    this.hasNext = false,
    this.hasPrevious = false,
    this.isInHand = false,
    this.waitsForOthers = false,
    this.canSeek = true,
    this.fit = VideoFit.fit,
    this.inPip = false,
    this.pipBeside = false,
    this.isFullscreen = false,
    this.rotationHeld = false,
  });

  /// A player that has just opened: it looks for links, and knows nothing else.
  factory PlayerViewState.initial({
    required MultimediaItem item,
    required PlayerCapabilities capabilities,
    Episode? episode,
  }) =>
      PlayerViewState(item: item, capabilities: capabilities, episode: episode);

  final PlayerStage stage;

  /// The one line there is to say about what the player is doing.
  final PlayerNotice? notice;

  /// Whether the device has no network and what plays needs one. The film may
  /// still play, from what is loaded.
  final bool offline;

  /// Whether the Wi-Fi first wants a sign-in: nothing loads until the person has
  /// done that.
  final bool signInWanted;

  /// Why nothing plays, on the failed stage.
  final PlayerFailure? failure;

  /// Why the last source was given up on, while the next one opens.
  final ({StreamResult source, PlayerFailure failure})? failReason;

  final PlayerStartupModel startup;

  /// Whether a picture is on screen: this attempt's own, or one kept from the
  /// attempt before.
  final bool pictureUp;

  /// Whether it is a live stream. While another source opens this can still be
  /// about the one before; with its first picture it is about that one.
  final bool isLive;

  /// The intro and the credits, where a source of them knows this episode.
  final List<SkipSegment> skipSegments;

  /// The next episode, while the up-next card offers it.
  final Episode? upNext;

  /// How many episodes [upNext] passes, which "Skip filler episodes" leaves out.
  final int upNextPasses;

  /// Why playback stopped with nothing playing after it, or null while it goes
  /// on.
  final EndedKind? ended;

  /// The stored place playback went on from, while there is a hint to say so.
  final ResumePoint? resumeHint;

  /// Where another device left the film, while the viewer is offered to go on
  /// from there.
  final ResumePoint? otherPlace;

  /// What the torrent server last said, and the name of the file the viewer
  /// picked out of a pack.
  final TorrentStatus? torrentStatus;
  final String? torrentFileLabel;

  final MultimediaItem item;
  final Episode? episode;

  /// Whether an episode follows this one, and whether one precedes it.
  final bool hasNext;
  final bool hasPrevious;

  /// Whether people watch the film together: it runs at its own speed then, and
  /// what a viewer does to it takes effect only where that is agreed.
  final bool isInHand;

  /// Whether the film stands and nobody has paused it: it waits for one of them.
  final bool waitsForOthers;

  /// Whether the system's controls may offer a seek: not where the server is
  /// known to send the film only from its start. The app's own bar stays.
  final bool canSeek;

  /// How the video is scaled: the viewer's setting as the player opened, and
  /// then whatever they last chose in it.
  final VideoFit fit;

  /// Whether the picture is in a small window, whoever's that is.
  final bool inPip;

  /// Whether that window stands beside the app, whose page stays where it is: the
  /// engine's own, as on Apple.
  final bool pipBeside;

  /// Whether the app itself is the small window, as on Android: it has room for
  /// the picture and for nothing else.
  bool get appInPip => inPip && !pipBeside;

  /// Whether a desktop's window is full screen, as the window says it.
  final bool isFullscreen;

  /// Whether a press of the rotate button holds the device against the video's
  /// shape.
  final bool rotationHeld;

  /// What this device offers, its form factor with it.
  final PlayerCapabilities capabilities;

  /// What the engine that plays can do. It can change while a source plays.
  final EngineCapabilities engine;

  /// Whether there is a picture-in-picture to go to: the engine's own, or
  /// Android's for the whole app. A television has no use for one.
  bool get canEnterPip =>
      capabilities.pip ||
      (engine.pip && capabilities.form != PlayerFormFactor.tv);

  /// This with other values. One that isn't named stays, so none can be taken
  /// away: the session builds each state whole.
  PlayerViewState copyWith({
    PlayerStage? stage,
    PlayerNotice? notice,
    bool? offline,
    bool? signInWanted,
    PlayerFailure? failure,
    ({StreamResult source, PlayerFailure failure})? failReason,
    PlayerStartupModel? startup,
    bool? pictureUp,
    bool? isLive,
    List<SkipSegment>? skipSegments,
    Episode? upNext,
    int? upNextPasses,
    EndedKind? ended,
    ResumePoint? resumeHint,
    ResumePoint? otherPlace,
    TorrentStatus? torrentStatus,
    String? torrentFileLabel,
    MultimediaItem? item,
    Episode? episode,
    bool? hasNext,
    bool? hasPrevious,
    bool? isInHand,
    bool? waitsForOthers,
    bool? canSeek,
    VideoFit? fit,
    bool? inPip,
    bool? pipBeside,
    bool? isFullscreen,
    bool? rotationHeld,
    PlayerCapabilities? capabilities,
    EngineCapabilities? engine,
  }) => PlayerViewState(
    stage: stage ?? this.stage,
    notice: notice ?? this.notice,
    offline: offline ?? this.offline,
    signInWanted: signInWanted ?? this.signInWanted,
    failure: failure ?? this.failure,
    failReason: failReason ?? this.failReason,
    startup: startup ?? this.startup,
    pictureUp: pictureUp ?? this.pictureUp,
    isLive: isLive ?? this.isLive,
    skipSegments: skipSegments ?? this.skipSegments,
    upNext: upNext ?? this.upNext,
    upNextPasses: upNextPasses ?? this.upNextPasses,
    ended: ended ?? this.ended,
    resumeHint: resumeHint ?? this.resumeHint,
    otherPlace: otherPlace ?? this.otherPlace,
    torrentStatus: torrentStatus ?? this.torrentStatus,
    torrentFileLabel: torrentFileLabel ?? this.torrentFileLabel,
    item: item ?? this.item,
    episode: episode ?? this.episode,
    hasNext: hasNext ?? this.hasNext,
    hasPrevious: hasPrevious ?? this.hasPrevious,
    isInHand: isInHand ?? this.isInHand,
    waitsForOthers: waitsForOthers ?? this.waitsForOthers,
    canSeek: canSeek ?? this.canSeek,
    fit: fit ?? this.fit,
    inPip: inPip ?? this.inPip,
    pipBeside: pipBeside ?? this.pipBeside,
    isFullscreen: isFullscreen ?? this.isFullscreen,
    rotationHeld: rotationHeld ?? this.rotationHeld,
    capabilities: capabilities ?? this.capabilities,
    engine: engine ?? this.engine,
  );

  /// Whether nothing is new in [next] but the figures of the torrent, which come
  /// every few seconds.
  bool sameButFigures(PlayerViewState next) =>
      torrentStatus != null &&
      next.torrentStatus != null &&
      copyWith(torrentStatus: next.torrentStatus) == next;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlayerViewState &&
          other.stage == stage &&
          other.notice == notice &&
          other.offline == offline &&
          other.signInWanted == signInWanted &&
          other.failure == failure &&
          other.failReason == failReason &&
          other.startup == startup &&
          other.pictureUp == pictureUp &&
          other.isLive == isLive &&
          listEquals(other.skipSegments, skipSegments) &&
          other.upNext == upNext &&
          other.upNextPasses == upNextPasses &&
          other.ended == ended &&
          other.resumeHint == resumeHint &&
          other.otherPlace == otherPlace &&
          other.torrentStatus == torrentStatus &&
          other.torrentFileLabel == torrentFileLabel &&
          other.item == item &&
          other.episode == episode &&
          other.hasNext == hasNext &&
          other.hasPrevious == hasPrevious &&
          other.isInHand == isInHand &&
          other.waitsForOthers == waitsForOthers &&
          other.canSeek == canSeek &&
          other.fit == fit &&
          other.inPip == inPip &&
          other.pipBeside == pipBeside &&
          other.isFullscreen == isFullscreen &&
          other.rotationHeld == rotationHeld &&
          other.capabilities == capabilities &&
          other.engine == engine;

  @override
  int get hashCode => Object.hashAll([
    stage,
    notice,
    offline,
    signInWanted,
    failure,
    failReason,
    startup,
    pictureUp,
    isLive,
    Object.hashAll(skipSegments),
    upNext,
    upNextPasses,
    ended,
    resumeHint,
    otherPlace,
    torrentStatus,
    torrentFileLabel,
    item,
    episode,
    hasNext,
    hasPrevious,
    isInHand,
    waitsForOthers,
    canSeek,
    fit,
    inPip,
    pipBeside,
    isFullscreen,
    rotationHeld,
    capabilities,
    engine,
  ]);
}
