import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

/// Waits until [isTrue]. After [limit] it fails, with what [orSay] says.
Future<void> waitUntil(
  FutureOr<bool> Function() isTrue, {
  required String Function() orSay,
  Duration limit = const Duration(seconds: 30),
}) async {
  final waited = Stopwatch()..start();
  while (!await isTrue()) {
    if (waited.elapsed > limit) {
      fail('After ${limit.inSeconds} s: ${orSay()}');
    }
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

/// The emulator of Android 9 has one decoder for pictures. It takes a few now and
/// then and gives none back, and nothing that the engine does sets it off. After
/// eight seconds FFmpeg goes on, and the app is told. No test can be red for that,
/// there alone.
final bool _hasSilentDecoder =
    _property('ro.build.version.sdk') == '28' &&
    _property('ro.kernel.qemu') == '1';

/// The emulators of Android 7 play sound of 48 kHz at the pace of 44.1, on the
/// screen as well as off it. The film keeps to its sound, so it takes 65 s for a
/// minute.
final bool hasSlowSound =
    const {'24', '25'}.contains(_property('ro.build.version.sdk')) &&
    _property('ro.kernel.qemu') == '1';

String _property(String name) =>
    '${Process.runSync('getprop', [name]).stdout}'.trim();

bool _isTheEmulators(PlayerEvent event) =>
    event is Failed &&
    event.recoverable &&
    event.message.startsWith('A decoder gives no picture') &&
    _hasSilentDecoder;

/// An engine on screen, with everything it says.
final class Harness {
  Harness._(this.engine) {
    engine.snapshots.listen(said.add);
    engine.events.listen((event) {
      if (_isTheEmulators(event)) return debugPrint('Not counted: $event');
      said.add(event);
    });
  }

  /// Listens to [engine], which somebody else puts on screen and lets go of.
  factory Harness.of(PlayerEngine engine) => Harness._(engine);

  /// Puts the engine that this app plays with on screen, or [engine]. It is let
  /// go of when the test ends.
  static Future<Harness> start(
    WidgetTester tester, {
    PlayerEngine? engine,
  }) async {
    final harness = Harness._(engine ?? SkyPlayerPlatform.create());
    addTearDown(harness.dispose);
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Builder(builder: harness.engine.buildSurface),
      ),
    );
    return harness;
  }

  /// To open something, call [open] here and not the engine's own: [event] and
  /// every failure go by it.
  final PlayerEngine engine;
  bool _isDisposed = false;

  /// Lets go of the engine, if that isn't done yet.
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    await engine.dispose();
  }

  /// Every [PlayerSnapshot] and every [PlayerEvent] so far, in order.
  final said = <Object>[];

  /// How much was [said] before the last [open].
  int _opened = 0;

  /// Opens [source], as [PlayerEngine.open] does.
  Future<void> open(
    PlaybackSource source, {
    Duration? start,
    bool autoPlay = true,
    BufferBudget budget = BufferBudget.test,
    TrackPreferences preferences = const TrackPreferences(),
    MediaMetadata? metadata,
    Duration? liveTargetOffset,
  }) {
    _opened = said.length;
    return engine.open(
      source,
      start: start,
      autoPlay: autoPlay,
      budget: budget,
      preferences: preferences,
      metadata: metadata,
      liveTargetOffset: liveTargetOffset,
    );
  }

  /// How many bytes the buffer may hold now: what holds of the budget on this
  /// device. That is a third of the app's memory at most, and the emulator of
  /// Android 9 gives an app 48 MiB of that. It is less when memory is short.
  Future<int> mayHold() async {
    final said = (await engine.stats()).extra['budget']!;
    return (double.parse(said.split(' ').first) * (1 << 20)).round();
  }

  /// Waits until [isTrue] for the current snapshot, and gives that. [what] names
  /// it in a failure. A state that may pass within milliseconds is to be looked
  /// for in [said] instead.
  Future<PlayerSnapshot> until(
    String what,
    bool Function(PlayerSnapshot snapshot) isTrue, {
    Duration limit = const Duration(seconds: 30),
  }) async {
    // Not what the stream brings: right after a seek that can still be from
    // before it.
    await waitUntil(
      () => isTrue(engine.current),
      orSay: () => 'not $what. $_last',
      limit: limit,
    );
    return engine.current;
  }

  /// Waits for a [T] that [where] takes, and gives it. One that came already
  /// counts too, if it came after the last [open], or after the first [after]
  /// things [said] where that is given.
  Future<T> event<T extends PlayerEvent>({
    bool Function(T event)? where,
    int? after,
    Duration limit = const Duration(seconds: 30),
  }) async {
    final from = after ?? _opened;
    Iterable<T> all() => said.skip(from).whereType<T>();
    Iterable<T> found() => all().where(where ?? (_) => true);
    await waitUntil(
      () => found().isNotEmpty,
      orSay: () => all().isEmpty
          ? 'no $T. $_last'
          : 'no $T that fits. ${all().length} came:${_lines(all())}\n$_last',
      limit: limit,
    );
    return found().first;
  }

  /// What the engine said last, of all since the last [open].
  String get _last {
    final since = said.skip(_opened);
    return since.isEmpty
        ? 'The engine said nothing.'
        : 'The engine said last:${_lines(since)}';
  }
}

/// The last few of [things], each on a line of its own.
String _lines(Iterable<Object> things) => [
  for (final it in things.skip(max(0, things.length - 8)))
    '\n  ${it is PlayerSnapshot ? _snapshot(it) : _event(it as PlayerEvent)}',
].join();

String _snapshot(PlayerSnapshot it) => [
  it.state.name,
  if (it.paused) 'paused',
  if (it.clock.playing) 'playing',
  'at ${it.clock.anchor} of ${it.duration}',
  'buffered to ${it.buffered}',
  if (it.videoWidth != null) '${it.videoWidth} x ${it.videoHeight}',
  if (it.clock.rate != 1) 'rate ${it.clock.rate}',
  if (it.volume != 1) 'volume ${it.volume}',
  if (it.isSeekable) 'seekable',
  if (it.seekableStart != null) 'from ${it.seekableStart} to ${it.seekableEnd}',
  if (it.isLive) 'live',
  if (it.liveOffset != null) '${it.liveOffset} behind the edge',
  if (it.atLiveEdge) 'at the edge',
  'route "${it.route}"',
].join(', ');

/// All that is in [it].
String _event(PlayerEvent it) => switch (it) {
  VideoSizeChanged(:final width, :final height) =>
    'VideoSizeChanged to $width x $height',
  DecoderSelected(:final type, :final name, :final hardware) =>
    'DecoderSelected for ${type.name}: $name, '
        '${hardware ? 'hardware' : 'software'}',
  TracksChanged(:final tracks) =>
    'TracksChanged to ${tracks.map(_track).toList()}',
  CuesChanged(:final cues, :final secondaryCues) =>
    'CuesChanged to ${cues.map(_cue).toList()} '
        'and ${secondaryCues.map(_cue).toList()}',
  PipChanged(:final active) => 'PipChanged to $active',
  RemoteCommand(:final action, :final position, :final handled) =>
    'RemoteCommand ${action.name}, at $position, '
        '${handled ? 'handled' : 'not handled'}',
  CapabilitiesChanged(:final capabilities) =>
    // ignore: invalid_use_of_protected_member
    'CapabilitiesChanged to ${capabilities.fields}',
  SoundMissing() => 'SoundMissing',
  Ended() => 'Ended',
  // It tells the rest itself, without an address.
  Failed() => '$it',
};

String _track(TrackInfo it) => [
  '${it.ref.type.name}:${it.ref.id}',
  '"${it.label}"',
  ?it.language,
  ?it.codec,
  if (it.width != null) '${it.width} x ${it.height}',
  if (it.frameRate != null) '${it.frameRate} fps',
  if (it.bitrate != null) '${it.bitrate} bit/s',
  if (it.channels != null) '${it.channels} channels',
  ?it.hdr,
  for (final flag in it.flags) flag.name,
  if (it.selected) 'selected',
].join(' ');

String _cue(TextCue it) => '${it.placement.name} "${it.text}"';
