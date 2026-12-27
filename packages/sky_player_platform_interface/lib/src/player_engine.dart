import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import 'buffer_budget.dart';
import 'capabilities.dart';
import 'events.dart';
import 'options.dart';
import 'osd.dart';
import 'playback_source.dart';
import 'snapshot.dart';
import 'stats.dart';
import 'subtitles.dart';
import 'tracks.dart';
import 'window.dart';

/// One native player. This package's README holds the rules every engine
/// follows, which these signatures can't say.
abstract interface class PlayerEngine {
  /// What this engine can do for what is open, or in general while nothing is.
  /// `CapabilitiesChanged` tells of a change.
  EngineCapabilities get capabilities;

  /// What this engine will be able to do for [source]. An engine with several
  /// routes inside it answers for the route that would play it. Ask before
  /// [open], to choose how the source is delivered.
  Future<EngineCapabilities> capabilitiesFor(PlaybackSource source);

  /// The whole state, at most 4 times a second. A change of
  /// [PlayerSnapshot.state], [PlayerSnapshot.paused], [PlayerSnapshot.volume],
  /// [PlayerSnapshot.isDormant], `clock.playing` or `clock.rate` is sent at
  /// once. Nothing is sent while nothing changes.
  Stream<PlayerSnapshot> get snapshots;

  /// The last snapshot.
  PlayerSnapshot get current;
  Stream<PlayerEvent> get events;

  /// The tracks of what is open, as of the last `TracksChanged`.
  List<TrackInfo> get tracks;

  Future<void> configure(EngineOptions options);

  /// Replaces what is open with [source]. The future ends when the engine has
  /// accepted the request. What comes of it arrives as snapshots and events.
  ///
  /// A null [start] means the beginning, or the live edge of a live stream: with
  /// a hint that [source] is live always the edge, also where a list still has
  /// its first part. One of zero means the beginning also where [source] may turn
  /// out to be live, as a list that lacks its last line may. When the same list
  /// then comes again without its first part, it is a channel's, and the engine
  /// goes to its edge by itself, once.
  ///
  /// A null [metadata] keeps what [setMediaMetadata] set last.
  ///
  /// With [keepPicture] the last picture of what was open stays until this one
  /// has its first, where `EngineCapabilities.keepsPicture` says so, and as long
  /// as there is one. Without it nothing of what was before is seen any more.
  ///
  /// With [autoPlay] false the source loads all the same. It becomes `ready`,
  /// paused, with its first picture on the screen.
  Future<void> open(
    PlaybackSource source, {
    Duration? start,
    bool autoPlay = true,
    required BufferBudget budget,
    TrackPreferences preferences = const TrackPreferences(),
    MediaMetadata? metadata,
    Duration? liveTargetOffset,
    bool keepPicture = false,
  });

  /// Gets [source] ready in the background without changing what plays. One
  /// source is held at a time: another [preload] replaces it, an [open] with the
  /// same address and headers takes it over, and any other [open], [stop] and
  /// [dispose] let go of it.
  Future<void> preload(PlaybackSource source, {required BufferBudget budget});

  /// Goes on with the film that is open from [source], another link to the same
  /// file. Picture, sound, tracks and place stay; only what isn't loaded yet
  /// comes from there.
  ///
  /// True once its server has shown that it has the same file: as large, and
  /// alike in a piece the engine holds already. [source] is what is open from
  /// then on, and a refusal of it is told like one after an [open]. False when
  /// nothing has changed: the engine keeps the old link, tells no [Failed] for
  /// the new one, and the app may [open] it. An engine or a film that can't do
  /// this answers false at once: HLS, DASH, channels, torrents and files here.
  /// Any other has its answer within ten seconds.
  ///
  /// Call it as soon as the link is there, however much is still loaded. A newer
  /// call ends one that still waits, with false, and so do [open], [stop] and
  /// [dispose].
  Future<bool> goOnFrom(PlaybackSource source);

  /// Lets go of the media: the state becomes `idle`. The engine stays usable.
  Future<void> stop();

  /// Starts nothing once the source has ended. Seek first, or [open] it again
  /// where [PlayerSnapshot.isSeekable] is false by then.
  Future<void> play();
  Future<void> pause();

  /// Does nothing while [PlayerSnapshot.isSeekable] is false. Of what may be a film
  /// in the making it goes to the nearest place there is, and stays where that
  /// would turn a step on into one back.
  Future<void> seekTo(Duration position, {SeekMode mode = SeekMode.exact});

  /// Goes to where a null start of [open] begins. It is a seek: `buffering`
  /// until it has landed, never `opening`.
  Future<void> seekToLiveEdge();

  /// Tells the engine a run of seeks is under way, so it can show frames fast.
  Future<void> setScrubbing(bool active);

  /// A small picture of the video within a minute of [position], to show beside
  /// the seek bar while the viewer drags. It is a JPEG or PNG of the video as it
  /// is shown: upright, in its pixel shape and in SDR colours, at most [maxWidth]
  /// pixels wide.
  ///
  /// The engine answers within a second. Null means none, or none yet: it goes
  /// on fetching, so ask again while the viewer holds the bar. Ask for one at a
  /// time. A newer call ends one that still waits, with null, and so do [open],
  /// [stop] and [dispose]. It never holds up playback.
  Future<Uint8List?> seekPreview(Duration position, {required int maxWidth});

  /// Shows the next picture, or the one before, and pauses there.
  Future<void> frameStep({bool backward = false});
  Future<void> setRate(double rate);

  /// 1.0 is 100 %.
  Future<void> setVolume(double volume);

  /// Does nothing when what is open has no such track any more.
  Future<void> selectTrack(TrackRef track);

  /// Shows a second subtitle track beside the first. Null hides it.
  Future<void> selectSecondarySubtitle(TrackRef? track);

  /// Adds [subtitle] and selects it, unless another pick comes meanwhile. True
  /// once it is in [tracks]. False when it could not be fetched or read, and what
  /// plays goes on as it was. False too when [open], [stop] or [dispose] came
  /// first.
  ///
  /// With `EngineCapabilities.controlsDrawnByEngine` one whose address is in
  /// [tracks] already is read anew, for there may be more in it by now: the app
  /// can't draw the lines that still come over the film. It stays the same track,
  /// what is selected stays so, and no line goes meanwhile. Other engines may
  /// list it twice.
  Future<bool> addSubtitle(ExternalSubtitle subtitle);
  Future<void> setSubtitleStyle(SubtitleStyle style);

  /// Lifts subtitles above the controls, by a fraction of the video area's
  /// height, and keeps lines of text off what covers a side of it, by fractions
  /// of its width. They stay as large and break where they must. Zero puts them
  /// back, and what isn't named is zero.
  ///
  /// An engine with one margin for both sides keeps the larger one on both.
  ///
  /// Subtitles that are pictures, and an ASS file's own lines where the engine
  /// draws those as the file has them, are laid into the room between the sides if
  /// something there reaches over the picture: as if that ended there, so they get
  /// smaller, each at the edge that it is at. What an ASS file puts at a place of
  /// its own stays on the picture.
  Future<void> setSubtitleInsets({
    double bottomFraction = 0,
    double leftFraction = 0,
    double rightFraction = 0,
  });

  /// Null means detect the encoding.
  Future<void> setSubtitleEncoding(String? charset);

  /// Sets both delays. A positive delay makes that stream later. An audio delay
  /// longer than [EngineCapabilities.audioDelayMost] is cut to it.
  Future<void> setDelays({
    Duration audio = Duration.zero,
    Duration subtitles = Duration.zero,
  });

  Future<void> setVideoFit(VideoFit fit);

  /// Scales the picture around its middle, then moves it by [panX] and [panY]:
  /// fractions of the video area's width and height, positive to the right and
  /// down. A [panX] of 0.25 moves it right by a quarter of the area.
  Future<void> setVideoTransform({
    double scale = 1,
    double panX = 0,
    double panY = 0,
  });

  /// True when picture-in-picture started.
  Future<bool> enterPictureInPicture();

  /// Whether leaving the app while it plays starts picture-in-picture.
  Future<void> setAutoPip(bool enabled);

  /// Whether it plays on while a phone, tablet or TV shows another app. When
  /// off, the default, the engine pauses as the app leaves the screen, and plays
  /// on at its return if that pause was its own. What is opened, or told to play,
  /// while the app is away waits for its return the same way. Picture-in-picture
  /// counts as on the screen. On a computer nothing pauses.
  Future<void> setBackgroundPlayback(bool enabled);

  /// What the system's media controls show. Null clears them.
  Future<void> setMediaMetadata(MediaMetadata? metadata);

  Future<PlaybackStats> stats();

  /// Where the app draws its controls, when the engine's window shows them.
  EngineOsd? get osd;

  /// The engine's own window, when it has one.
  EngineWindow? get window;

  /// The widget that shows the video, in the tree at most once at a time, and
  /// from [open] on (rule 5).
  Widget buildSurface(BuildContext context);
  Future<void> dispose();
}

typedef PlayerEngineFactory = PlayerEngine Function();

/// Where a platform's engine package announces itself. Each engine package
/// calls [register] from its `registerWith()`.
abstract final class SkyPlayerPlatform {
  static PlayerEngineFactory? _factory;
  static EngineCapabilities? _capabilities;

  /// The registered engine, or null. Tests put it back to null, which takes
  /// [capabilities] away too.
  static PlayerEngineFactory? get factory => _factory;
  static set factory(PlayerEngineFactory? f) {
    _factory = f;
    _capabilities = null;
  }

  static bool get isRegistered => _factory != null;

  /// What this platform's engine can do before it has opened anything, for the
  /// app's pages without a player, such as the settings. Null when the package
  /// didn't say. Once an engine is there, its own [PlayerEngine.capabilities]
  /// count (rule 9).
  static EngineCapabilities? get capabilities => _capabilities;

  /// Announces [f] as the engine of this platform, with what it can do before
  /// it has opened anything. It replaces what was registered before.
  static void register(
    PlayerEngineFactory f, {
    EngineCapabilities? capabilities,
  }) {
    _factory = f;
    _capabilities = capabilities;
  }

  static PlayerEngine create() {
    final f = factory;
    if (f == null) {
      throw StateError('No player engine is registered for this platform');
    }
    return f();
  }
}
