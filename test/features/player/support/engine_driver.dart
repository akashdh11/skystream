/// The screen's own tests: the player's screen on `FakePlayerEngine`, spoken to
/// through `vlc_screen_harness.dart`.
///
/// A test file says `void main() => onEveryEngine(_cases);`, and its cases talk
/// to the engine with `pumpPlayer`, `sendEvent(snapshot(…))` and
/// `sendFirstFrame`. What a case needs beside those is here. A case about what
/// one engine can do and another can't goes into `neutral/`, on an engine of
/// its own.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_test/flutter_test.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart' show Override;
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';
import 'package:sky_player_platform_interface/testing.dart';
import 'package:skystream/features/player/application/playback_notifier.dart';
import 'package:skystream/features/player/data/engine/player_engine_provider.dart';
import 'package:skystream/features/player/domain/track_language.dart';

import '../vlc_screen_harness.dart';
import 'neutral_player_harness.dart';
import 'played_film.dart';
import 'player_finders.dart';

/// Declares [cases] on an engine that can do everything the port knows.
void onEveryEngine(void Function() cases) {
  setUp(() {
    debugMonotonicMicros = 0;
    engineStandIn = _PortEngine();
  });
  tearDown(() {
    debugMonotonicMicros = null;
    engineStandIn = null;
  });
  cases();
}

/// The stand-in of the case that runs.
_PortEngine get _port => engineStandIn! as _PortEngine;

/// The port's engine opens or closes a small window of its own, beside the app,
/// as Apple's does.
Future<void> setEnginesPip(WidgetTester tester, {required bool on}) async {
  _port.engine.send(PipChanged(on));
  await tester.pump();
}

/// What draws the picture.
Finder get engineSurface => find.byKey(FakePlayerEngine.surfaceKey);

/// [engineSurface], also while it is kept out of sight.
Finder get engineSurfaceAnywhere =>
    find.byKey(FakePlayerEngine.surfaceKey, skipOffstage: false);

/// The app pauses the engine, as any of its buttons does.
Future<void> pausePlayback(WidgetTester tester) =>
    playerHooks(tester).debugPlayback.pause();

/// The app plays the engine on.
Future<void> resumePlayback(WidgetTester tester) =>
    playerHooks(tester).debugPlayback.play();

/// A source the engine was told to open: its address, the place in milliseconds
/// or null for none, and whether it was to play at once.
typedef EngineOpen = ({String url, int? at, bool plays});

/// Every open the engine was told, in order.
List<EngineOpen> engineOpens() => [
  for (final call in opens(_port.engine)) _openOf(call),
];

/// Everything the engine was told, in order, as a list that grows with it. It
/// is the first screen's.
List<String> engineCalls() => _port.engine.calls;

/// Where in [engineCalls] the engine was told to open [url], or -1.
int callThatOpened(String url) =>
    engineCalls().indexWhere((call) => call.startsWith('open:$url@'));

/// Where in [engineCalls] the engine was let go of for good, or -1.
int callThatLetGo() => engineCalls().indexOf('dispose');

/// Where the engine was sent, in milliseconds, in order.
List<int> placesSought() => [
  for (final call in _port.engine.calls)
    if (call.startsWith('seek:')) int.parse(call.split(':')[1]),
];

/// The [EngineOpen] of `open:<address>@<ms>`, with `@default` for no place and
/// `:paused` behind it.
EngineOpen _openOf(String call) {
  final plays = !call.endsWith(':paused');
  final said = plays ? call : call.substring(0, call.length - ':paused'.length);
  final at = said.lastIndexOf('@');
  return (
    url: said.substring('open:'.length, at),
    at: int.tryParse(said.substring(at + 1)),
    plays: plays,
  );
}

/// Time enough for a seek to have reached the engine.
const Duration seekHeard = Duration(milliseconds: 400);

/// The viewer seeks to [place], and the engine hears it.
Future<void> seekPlayback(WidgetTester tester, Duration place) async {
  final sought = playerHooks(tester).debugPlayback.seekTo(place);
  await tester.pump(seekHeard);
  await sought;
}

/// The film is at the place it was sent to last.
Future<void> seekLands(WidgetTester tester) =>
    seekArrives(tester, _port.engine);

/// How often the engine was told to play on, beside its opens.
int playsAsked() => _timesTold('play');

/// How often the engine was told to pause.
int pausesAsked() => _timesTold('pause');

int _timesTold(String word) =>
    _port.engine.calls.where((call) => call == word).length;

/// Every volume the engine was sent, in percent, in order.
List<int> volumesAsked() => [
  for (final call in _port.engine.calls)
    if (call.startsWith('volume:')) _percentOf(call),
];

int _percentOf(String volume) =>
    (double.parse(volume.substring('volume:'.length)) * 100).round();

/// Every speed the engine was sent, in order.
List<double> speedsAsked() => [
  for (final call in _port.engine.calls)
    if (call.startsWith('rate:')) double.parse(call.substring('rate:'.length)),
];

/// What the engine was told to do with the playback, in the words of the tables
/// of keys and effects.
List<String> playbackEffects() => [
  for (final call in _port.engine.calls)
    ...switch (call.split(':')) {
      ['play' || 'pause'] => [call],
      ['seek', final place, ...] => ['seekTo $place'],
      ['volume', _] => ['setVolume ${_percentOf(call)}'],
      ['rate', final rate] => ['setPlaybackSpeed $rate'],
      ['live-edge'] => ['seekToLiveEdge'],
      _ => const <String>[],
    },
];

/// Leaves out what the engine was told until now.
void forgetCalls() => _port.forgetCalls();

/// Every audio track the engine was asked for, by its number in the film, in
/// order.
List<int> audioAsked() => _tracksAsked(TrackType.audio);

/// [audioAsked] of the subtitles; -1 where they were turned off.
List<int> subtitlesAsked() => _tracksAsked(TrackType.text);

List<int> _tracksAsked(TrackType type) => [
  for (final call in _port.engine.calls) ?_trackOf(call, type),
];

/// The track of [type] that [call] of the port's engine asks for,
/// `track:<type>:<id>`: -1 for none, and null where it asks for something else.
int? _trackOf(String call, TrackType type) {
  final asked = 'track:${type.name}:';
  if (!call.startsWith(asked)) return null;
  final id = call.substring(asked.length);
  return id == TrackRef.offId ? -1 : int.tryParse(id);
}

/// The audio languages the engine was asked for with its last source, best
/// first.
List<String> languagesAsked() => _port.engine.lastPreferences!.audioLanguages;

/// Whether the subtitle file at [address] is on.
bool showsFile(String address) => _port.shownFile?.endsWith(address) ?? false;

/// The subtitle files the engine was given beside those that came with its
/// source.
int filesAdded() =>
    _port.engine.calls.where((call) => call.startsWith('subtitle:')).length;

/// How large the engine was told to show its subtitles.
double get subtitleScaleAsked => _port.engine.lastStyle!.fontScale;

/// The heights the stream comes in, tallest first: the engine lists them as its
/// video tracks.
void tellHeights(List<int> heights) => _port.tellHeights(heights);

/// How many engines the screen has made.
int enginesMade() => _port.made;

/// The tallest picture the engine was asked for with its last source, or null
/// where it was given no limit.
int? heightCapAsked() => _port.engine.lastPreferences!.maxVideoHeight;

/// The audio delay the engine plays with. It keeps what it was told last over
/// an open (rule 8).
Duration audioDelayOn() => switch (_port.engine.calls.lastWhere(
  (call) => call.startsWith('delays:'),
  orElse: () => 'delays:0:0',
)) {
  final call => Duration(milliseconds: int.parse(call.split(':')[1])),
};

/// [film] plays, without a screen, for a test of one of the player's widgets:
/// its timers are of the zone this is called in, so in the body.
/// [closePlayback] ends it. The engine [readsFiles], or leaves the subtitle
/// files to the app.
Future<PlaybackNotifier> openPlayback(
  PlayedFilm film, {
  bool readsFiles = true,
}) async {
  final engine = _port.engine;
  if (!readsFiles) {
    engine.changeCapabilities(
      engine.capabilities.copyWith(externalSubtitles: false),
    );
  }
  _port.film = film;
  final playback = PlaybackNotifier(engine);
  _closings[playback] = () {
    playback.dispose();
    unawaited(engine.dispose());
  };
  await engine.open(
    LocalSource(Uri.file('/film.mkv')),
    budget: const BufferBudget(
      maxBytes: 1 << 24,
      minBuffer: Duration(seconds: 15),
      maxBuffer: Duration(seconds: 50),
      startBuffer: Duration(seconds: 1),
      afterRebuffer: Duration(seconds: 2),
      backBuffer: Duration.zero,
      diskCacheBytes: 0,
    ),
  );
  return playback;
}

void closePlayback(PlaybackNotifier playback) => _closings[playback]!();
final _closings = Expando<void Function()>();

/// [time] goes by, on the test's clock and on the port's.
Future<void> timePasses(WidgetTester tester, Duration time) async {
  debugMonotonicMicros = debugMonotonicMicros! + time.inMicroseconds;
  await tester.pump(time);
}

/// What the panel calls the track the film names [name]: its title, or its
/// language where it has none.
String trackRow(String name) {
  final (:title, :language) = _readName(name);
  return title.isEmpty ? language ?? name : title;
}

/// The source stops answering, with the picture where it is.
void stopAnswering() {
  final engine = _port.engine;
  final PlayerSnapshot(:clock) = engine.current;
  engine.emit(
    engine.current.copyWith(
      state: PlaybackState.buffering,
      clock: PlaybackClock(
        anchor: clock.anchor,
        anchorMicros: skyMonotonicMicros(),
        rate: clock.rate,
        playing: false,
      ),
    ),
  );
}

/// The source is none that an engine can play, so the next one has its turn.
void cannotPlay() => _port.engine.fail(FailureKind.unsupported);

/// The engine takes its time over the next source, until the completer
/// completes.
Completer<void> holdNextOpen() {
  final engine = _port.engine;
  final opening = Completer<void>();
  engine.onOpen = () {
    engine.onOpen = null;
    return opening.future;
  };
  return opening;
}

/// `Track 2 - [Hindi]` and `Hindi 5.1 - [Hindi]`: a track's title, or its
/// number where it has none, and its language.
final RegExp _named = RegExp(r'^(.*?)(?: - \[(.+)\])?$');
final RegExp _numbered = RegExp(r'^Track \d+$');

/// The title and the language in [name]. A number is no title.
({String title, String? language}) _readName(String name) {
  final match = _named.firstMatch(name)!;
  final title = match[1]!;
  return (title: _numbered.hasMatch(title) ? '' : title, language: match[2]);
}

/// The engine behind the calls of the screen harness: what they say of a film,
/// it says in the port's words.
///
/// The port's clock stands still, so a place in a test is the one the test
/// named, however long the test takes.
final class _PortEngine implements EngineStandIn {
  /// The engine of the screen that is up. Each screen makes its own.
  FakePlayerEngine engine = FakePlayerEngine();

  /// How many were made for a screen.
  int made = 0;

  PlayedFilm? _film;

  /// The engine whose calls were read last, and how many.
  FakePlayerEngine? _heard;
  int _calls = 0;

  /// The subtitle file that is on, by its address.
  String? _file;

  /// The heights of what is open.
  List<int> _heights = const [];

  void tellHeights(List<int> heights) {
    _hear();
    _heights = heights;
    _list();
  }

  String? get shownFile {
    _hear();
    return _file;
  }

  void forgetCalls() {
    _hear();
    engine.calls.clear();
    _calls = 0;
  }

  /// What the film has on is asked with everything heard.
  void _hear() => _film == null ? takePicks() : _film!.activeSubtitleId;

  @override
  set film(PlayedFilm film) => _film = film..player = this;

  @override
  List<TrackPick> takePicks() {
    if (!identical(_heard, engine)) {
      _heard = engine;
      _calls = 0;
      _file = null;
    }
    // A test may have cleared the list itself.
    if (engine.calls.length < _calls) _calls = 0;
    final fresh = engine.calls.skip(_calls).toList();
    _calls += fresh.length;
    const text = 'track:text:', added = 'subtitle:';
    final picks = <TrackPick>[];
    for (final call in fresh) {
      if (_trackOf(call, TrackType.audio) case final id?) {
        picks.add((audio: true, id: id));
      } else if (_trackOf(call, TrackType.text) case final id?) {
        _file = null;
        picks.add((audio: false, id: id));
      } else if (call.startsWith(text) || call.startsWith(added)) {
        // Any other name is a file's address.
        _file = call.substring((call.startsWith(text) ? text : added).length);
        picks.add((audio: false, id: -1));
      } else if (call.startsWith('open:')) {
        _file = null;
        _heights = const [];
      }
    }
    return picks;
  }

  /// The subtitle files: those that came with the source, and those that were
  /// added since.
  List<TrackInfo> get _files {
    final own = [
      for (final file in engine.lastSource?.subtitles ?? <ExternalSubtitle>[])
        TrackInfo(
          ref: TrackRef(TrackType.text, '${file.uri}'),
          label: file.label ?? '',
          language: file.language,
          flags: const {TrackFlag.external},
        ),
    ];
    return [
      for (final file in [
        ...own,
        for (final track in engine.tracks)
          if (track.flags.contains(TrackFlag.external) &&
              own.every((file) => file.ref != track.ref))
            track,
      ])
        file.withSelected(file.ref.id == _file),
    ];
  }

  /// The tracks of what plays, in the port's words.
  List<TrackInfo> _tracksOf(PlayedFilm film) => [
    for (final track in film.audio)
      _trackInfo(TrackType.audio, track, active: film.activeAudioId),
    for (final track in film.subtitle)
      _trackInfo(TrackType.text, track, active: film.activeSubtitleId),
  ];

  static TrackInfo _trackInfo(
    TrackType type,
    Map<String, Object?> track, {
    required int active,
  }) {
    final (:title, :language) = _readName(track['name']! as String);
    final id = track['id']! as int;
    return TrackInfo(
      ref: TrackRef(type, '$id'),
      label: title,
      language: track['language'] as String? ?? languageCodeOf(language),
      flags: {
        if (title.contains('Commentary')) TrackFlag.commentary,
        if (title.contains('Forced')) TrackFlag.forced,
      },
      selected: id == active,
    );
  }

  /// Lists the tracks where they have changed. Another source starts with none.
  void _list() {
    _hear();
    final tracks = [
      for (final height in _heights)
        TrackInfo(
          ref: TrackRef(TrackType.video, '$height'),
          label: '',
          height: height,
        ),
      if (_film case final film?) ..._tracksOf(film),
      ..._files,
    ];
    if (!listEquals(tracks, engine.tracks)) engine.setTracks(tracks);
  }

  @override
  Override get asTheEngine => playerEngineBuilderProvider.overrideWithValue(
    // The first takes the one that is here, so that a test can hold on to what
    // it is told before there is a screen.
    () {
      made++;
      return engine = engine.calls.isEmpty ? engine : FakePlayerEngine();
    },
  );

  @override
  int? get opensAt {
    final PlayerSnapshot(:state, :clock) = engine.current;
    final at = clock.anchor.inMilliseconds;
    return state == PlaybackState.opening && at > 0 ? at : null;
  }

  @override
  void say(Map<String, Object?> event) {
    final state = event['state']! as String;
    final over = state == 'ended' || state == 'error';
    // An end or an error that names no length comes where the film is, and so
    // does one at zero.
    if (over && event['position'] == 0) {
      event = {
        ...event,
        'position': engine.current.clock.anchor.inMilliseconds,
      };
    }
    if (!over) _list();
    if (!over || event['duration'] != 0) _tell(event);
    switch (state) {
      case 'ended':
        engine.end();
      case 'error':
        engine.fail(FailureKind.unknown);
    }
  }

  void _tell(Map<String, Object?> event) {
    final position = Duration(milliseconds: event['position']! as int);
    final duration = Duration(milliseconds: event['duration']! as int);
    final before = engine.current.state;
    final state = switch (event['state']) {
      // At zero there is nothing to show yet.
      'playing'
          when position == Duration.zero &&
              (before == PlaybackState.opening ||
                  before == PlaybackState.buffering) =>
        PlaybackState.buffering,
      'opening' => PlaybackState.opening,
      'buffering' => PlaybackState.buffering,
      'playing' || 'paused' => PlaybackState.ready,
      'ended' || 'error' => before,
      final other => throw ArgumentError.value(other, 'state'),
    };
    final paused = event['state'] == 'paused';
    // A hundred is what [snapshot] says when a test names no volume.
    final volume = event['volume'] as int?;
    final speed = event['playbackSpeed'] as double?;
    // The picture's, as it is shown.
    final size = event['videoSize'] as Map<String, Object?>?;
    // A case names its place in a live window as a share of it, and the port
    // the window's two ends.
    final share = event['positionFraction'] as double?;
    final start = share == null ? null : position - duration * share;
    engine.emit(
      engine.current.copyWith(
        state: state,
        paused: paused,
        clock: PlaybackClock(
          anchor: position,
          anchorMicros: skyMonotonicMicros(),
          rate: speed == null || speed == 1 ? engine.current.clock.rate : speed,
          playing: state == PlaybackState.ready && !paused,
        ),
        volume: volume == null || volume == 100 ? null : volume / 100,
        duration: start == null ? duration : Duration.zero,
        isSeekable: event['isSeekable']! as bool,
        isLive: event['isLive'] == true || toldLive(engine),
        seekableStart: start,
        seekableEnd: start == null ? null : start + duration,
        videoWidth: size?['width'] as int?,
        videoHeight: size?['height'] as int?,
      ),
    );
  }
}
