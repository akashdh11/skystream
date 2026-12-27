// The plugin's shell, without a film: what the native players can do, what they
// refuse, and that nothing gets lost or mixed up on the way.
//
// Here, in example/:
//   flutter test integration_test/bridge_test.dart -d macos
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_darwin/sky_player_darwin.dart';
import 'package:sky_player_platform_interface/pigeon.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'support/harness.dart';

const _diagnostics = SkyPlayerDarwinDiagnostics();

/// What the package's class doesn't offer: only this file needs it.
const _channel = MethodChannel('dev.akash.skyplayer/diagnostics');

RemoteSource _remote(
  String uri, {
  MediaType mediaType = MediaType.progressive,
  Map<String, String> keys = const {},
  DrmScheme drm = DrmScheme.none,
}) => RemoteSource(
  uri: Uri.parse(uri),
  mediaType: mediaType,
  clearKeys: keys,
  drm: drm,
);

final _film = _remote('http://media.test/film.mkv');
final _widevine = _remote(
  'http://media.test/film.mpd',
  mediaType: MediaType.dash,
  drm: DrmScheme.widevine,
);

/// mpv opens it, and nobody answers there.
final _forMpv = _remote('rtmp://media.test/live/a');

/// The player can't read it, though Dart can.
final _unreadable = Uri();
final _broken = RemoteSource(
  uri: _unreadable,
  mediaType: MediaType.progressive,
);

void main() {
  startDeviceTests();

  tearDown(() async {
    expect(await _diagnostics.setFacts(), isTrue);
    expect(await _diagnostics.sendAllToMpv(false), isTrue);
  });

  group('capabilities', () {
    Future<EngineCapabilities> native() async {
      final api = SkyPlayerHostApi();
      final player = await api.create();
      addTearDown(() => api.dispose(player));
      return capabilitiesFromMessage(await api.capabilities(player));
    }

    testWidgets('are those of the Dart constant', (tester) async {
      final said = await native();
      // What this screen shows.
      expect(said.copyWith(hdrOutput: false), darwinGeneralCapabilities);
    });

    testWidgets('follow the facts, until those are put back', (tester) async {
      // A Mac asks the screen once more when the window comes to the front.
      await Future<void>.delayed(const Duration(seconds: 2));
      final before = await native();
      final after = before.copyWith(
        clearKeyMultiKey: false,
        hdrOutput: !before.hdrOutput,
      );
      final rig = Rig();
      await rig.until('it has asked', () => rig.engine.capabilities == before);

      await _diagnostics.setFacts(
        mpvFfmpegVersion: '8.0.1',
        displaySupportsHdr: !before.hdrOutput,
      );
      expect(await native(), after);
      // Who is there already hears of it.
      await rig.until('it is told', () => rig.engine.capabilities == after);

      await _diagnostics.setFacts();
      expect(await native(), before);
      await rig.until('it is told', () => rig.engine.capabilities == before);
    });

    testWidgets('are those of mpv when all is sent to it', (tester) async {
      final engine = Rig().engine;
      expect((await engine.capabilitiesFor(_film)).name, 'aether');
      await _diagnostics.sendAllToMpv(true);
      expect((await engine.capabilitiesFor(_film)).name, 'mpv');
      await _diagnostics.sendAllToMpv(false);
      expect((await engine.capabilitiesFor(_film)).name, 'aether');
    });

    testWidgets('are for each source those of the way it would play', (
      tester,
    ) async {
      // These three together tell the ways apart.
      ({bool adapts, bool cachesOnDisk, String name}) column(
        EngineCapabilities can,
      ) => (
        adapts: can.adaptiveBitrate,
        cachesOnDisk: can.diskCache,
        name: can.name,
      );
      const bypass = (adapts: true, cachesOnDisk: false, name: 'aether');
      const loopback = (adapts: false, cachesOnDisk: true, name: 'aether');
      const mpv = (adapts: false, cachesOnDisk: false, name: 'mpv');
      final key = {'0' * 32: '1' * 32};
      final uri = Uri.parse('http://media.test/film.mkv');
      final engine = Rig().engine;
      for (final (source, expected) in [
        (_remote('http://media.test/a.m3u8', mediaType: MediaType.hls), bypass),
        (_film, loopback),
        (TorrentSource(uri), loopback),
        (LocalSource(Uri.file('/films/film.mkv')), loopback),
        (_remote('http://media.test/a.mpd', mediaType: MediaType.dash), mpv),
        (
          _remote(
            'http://media.test/a.m3u8',
            mediaType: MediaType.hls,
            drm: DrmScheme.clearKey,
            keys: key,
          ),
          mpv,
        ),
        (_remote('rtmp://media.test/live/a'), mpv),
        // Nothing plays these: the general answer.
        (_widevine, loopback),
        (RemoteSource(uri: _unreadable, mediaType: MediaType.hls), loopback),
      ]) {
        expect(
          column(await engine.capabilitiesFor(source)),
          expected,
          reason: '$source',
        );
      }
    });
  });

  group('an open', () {
    testWidgets('of an address that cannot be read fails', (tester) async {
      final rig = Rig();
      await rig.open(_broken);
      await rig.until('it fails', () => rig.failures.isNotEmpty);
      expect(rig.failures.single.kind, FailureKind.unsupported);
      expect(rig.now.state, PlaybackState.failed);
      expect(rig.now.route, isEmpty);
      expect(
        await rig.engine.addSubtitle(ExternalSubtitle(uri: _unreadable)),
        isFalse,
      );
    });

    testWidgets('of a Widevine source fails with drm', (tester) async {
      final rig = Rig();
      await rig.open(_widevine);
      await rig.until('it fails', () => rig.failures.isNotEmpty);
      expect(rig.failures.single.kind, FailureKind.drm);
      expect(rig.now.state, PlaybackState.failed);
    });

    testWidgets('silences the one right before it', (tester) async {
      final rig = Rig();
      final first = rig.open(_widevine);
      await rig.open(_broken);
      await first;
      await rig.until('the second fails', () => rig.failures.isNotEmpty);
      await rig.engine.stats();
      expect(rig.failures.single.kind, FailureKind.unsupported);
    });

    testWidgets('is for the engine it was asked of', (tester) async {
      final one = Rig();
      final other = Rig();
      await one.open(_broken);
      await one.until('it fails', () => one.failures.isNotEmpty);
      await other.engine.stats();
      expect(other.snapshots, isEmpty);
      expect(other.failures, isEmpty);

      await other.open(_widevine);
      await other.until('it fails', () => other.failures.isNotEmpty);
      expect(other.failures.single.kind, FailureKind.drm);
      expect(other.now.state, PlaybackState.failed);
      await one.engine.stats();
      expect(one.failures.single.kind, FailureKind.unsupported);
      // There is one of each engine, so the player that had them lets go.
      expect(one.now.state, PlaybackState.idle);
    });

    testWidgets('can be left in the middle', (tester) async {
      final rig = Rig();
      final opening = rig.open(_forMpv);
      await rig.dispose();
      await opening;

      // The native player is gone, and the next one works.
      final api = SkyPlayerHostApi();
      final player = await api.create();
      final gone = Future.wait([api.dispose(player), api.play(player)]);
      await expectLater(
        gone,
        throwsA(
          isA<PlatformException>().having((it) => it.code, 'code', 'no-player'),
        ),
      );
      final next = Rig();
      await next.open(_broken);
      await next.until('it fails', () => next.failures.isNotEmpty);
    });
  });

  testWidgets('the surface comes, moves and goes', (tester) async {
    final rig = Rig();
    final other = Rig();
    // Flutter throws when nobody makes the native view.
    final surface = Builder(builder: rig.engine.buildSurface);
    Future<void> show(Widget child) async {
      await tester.pumpWidget(
        Directionality(textDirection: TextDirection.ltr, child: child),
      );
      // The native side has answered what was asked of it so far.
      await tester.pump();
      await other.engine.stats();
      expect(tester.takeException(), isNull);
    }

    await show(surface);
    await show(Center(child: SizedBox.square(dimension: 200, child: surface)));
    await rig.dispose();
    await show(surface);
    await show(const SizedBox());
  });

  group('every field arrives', () {
    testWidgets('in Dart', (tester) async {
      final heard = <Object>[];
      SkyPlayerEventApi.setUp(_Recorder(heard));
      // A player that only this test knows: the ids go up from one.
      const player = 12345;

      final stats = (await _channel.invokeListMethod<List<Object?>>(
        'sendExamples',
        player,
      ))!;
      await waitUntil(
        'all are there',
        () => heard.length >= 9 * _Values.rounds,
        seen: () => '${heard.length} messages',
      );

      var next = 0;
      for (var round = 0; round < _Values.rounds; round++) {
        expect(heard[next++], _snapshot(round), reason: 'round $round');
        for (final expected in _events(round)) {
          expect(heard[next++], expected, reason: 'round $round');
        }
        final said = heard[next++] as EventMessage;
        expect(said.openId, round + 1);
        expect(said.kind, EventKindMessage.capabilitiesChanged);
        expect(
          said.capabilities,
          _capabilities(round, said.capabilities!),
          reason: 'round $round',
        );
        expect(StatsMessage.decode(stats[round]), _stats(round));
      }
      expect(heard, hasLength(next));
    });

    /// What the native side makes of [message].
    Future<Object?> read(Object message) {
      final bytes = SkyPlayerHostApi.pigeonChannelCodec.encodeMessage(message)!;
      return _channel.invokeMethod('read', Uint8List.sublistView(bytes));
    }

    testWidgets('in the native player', (tester) async {
      for (var round = 0; round < _Values.rounds; round++) {
        final reason = 'round $round';
        final (request, itsFields) = _request(round);
        expect(await read(request), itsFields, reason: reason);
        final (options, theirFields) = _options(round);
        expect(await read(options), theirFields, reason: reason);
        final any = _Values(round);
        for (final values in [
          TrackTypeMessage.values,
          VideoFitMessage.values,
        ]) {
          final value = any.one<Enum>(values);
          expect(await read(value), value.name);
        }
        final style = styleToMessage(const SubtitleStyle())
          ..assRendering = any.one(AssRenderingMessage.values);
        expect(await read(style), style.assRendering.name);
      }
    });

    testWidgets('but for an address that cannot be read', (tester) async {
      final (request, fields) = _request(0);
      final [first, second] = request.source.subtitles;
      request.source.subtitles = [first..uri = 'http://[', second];
      request.metadata!.artworkUri = 'http://[';
      final source = fields['source']! as Map<String, Object?>;
      source['subtitles'] = [(source['subtitles']! as List<Object?>).last];
      (fields['metadata']! as Map<String, Object?>)['artworkUrl'] = null;
      expect(await read(request), fields);
      expect(await read(first), isNull);

      request.source.uri = '';
      expect(await read(request), isNull);
    });
  });
}

final class _Recorder implements SkyPlayerEventApi {
  _Recorder(this.heard);

  final List<Object> heard;

  @override
  Future<void> onEvent(int playerId, EventMessage event) async {
    if (playerId == 12345) heard.add(event);
  }

  @override
  Future<void> onSnapshot(int playerId, SnapshotMessage snapshot) async {
    if (playerId == 12345) heard.add(snapshot);
  }
}

/// The values of one message, as `MessageExamples.swift` counts them: no two of
/// a message are alike. Flags are, but not in all the rounds: a round shows one
/// binary digit of each flag's number. And each enum goes through all its cases.
/// In the last round everything that may be missing is.
final class _Values {
  _Values(this.round);

  static const rounds = 9;

  final int round;
  int _numbers = 0;
  int _flags = 0;

  int number() => 1000 * (round + 1) + ++_numbers;
  double real() => number() + 0.5;
  String text() => 'text ${number()}';
  bool flag() => (++_flags >> round) & 1 == 1;
  T one<T>(List<T> cases) => cases[round % cases.length];
  T? maybe<T>(T value) => round == rounds - 1 ? null : value;
}

const _routes = [
  'aether.loopback',
  'aether.bypass',
  'aether.software',
  'aether.audio',
  'mpv',
];

/// Without `tls`: Apple's systems and mpv know every version that a server may
/// speak, so the native side has no such word.
final _failures = [
  for (final kind in FailureKindMessage.values)
    if (kind != FailureKindMessage.tls) kind,
];

// Below, the fields stand in the order in which the native side counts them.

SnapshotMessage _snapshot(int round) {
  final any = _Values(round);
  return SnapshotMessage(
    openId: round + 1,
    seekId: round + 101,
    state: any.one(PlaybackStateMessage.values),
    paused: any.flag(),
    positionMs: any.number(),
    playing: any.flag(),
    rate: any.real(),
    durationMs: any.number(),
    bufferedMs: any.number(),
    isSeekable: any.flag(),
    isLive: any.flag(),
    atLiveEdge: any.flag(),
    volume: any.real(),
    route: any.maybe(any.one(_routes)) ?? '',
    seekableStartMs: any.maybe(any.number()),
    seekableEndMs: any.maybe(any.number()),
    liveOffsetMs: any.maybe(any.number()),
    videoWidth: any.maybe(any.number()),
    videoHeight: any.maybe(any.number()),
    bufferedFromMs: any.maybe(any.number()),
    // What it has let go of unseen it opens again at the first word.
    isDormant: false,
  );
}

/// All events but the last one, which has [_capabilities].
List<EventMessage> _events(int round) {
  final any = _Values(round);
  final openId = round + 1;
  return [
    EventMessage(
      openId: openId,
      kind: EventKindMessage.failed,
      failureKind: any.one(_failures),
      message: any.text(),
      httpStatus: any.maybe(any.number()),
      recoverable: any.flag(),
    ),
    EventMessage(
      openId: openId,
      kind: EventKindMessage.tracksChanged,
      tracks: [_track(any), _track(any)],
    ),
    EventMessage(
      openId: openId,
      kind: EventKindMessage.videoSizeChanged,
      width: any.number(),
      height: any.number(),
    ),
    EventMessage(
      openId: openId,
      kind: EventKindMessage.cuesChanged,
      cues: [_cue(any), _cue(any)],
      secondaryCues: any.maybe([_cue(any)]),
    ),
    EventMessage(
      openId: openId,
      kind: EventKindMessage.decoderSelected,
      decoderName: any.text(),
      decoderTrackType: any.one(TrackTypeMessage.values),
      decoderHardware: any.flag(),
    ),
    EventMessage(
      openId: openId,
      kind: EventKindMessage.pipChanged,
      pipActive: any.flag(),
    ),
    EventMessage(
      openId: openId,
      kind: EventKindMessage.remoteCommand,
      remoteAction: any.one(RemoteActionMessage.values),
      remotePositionMs: any.maybe(any.number()),
      remoteHandled: any.flag(),
    ),
  ];
}

TrackMessage _track(_Values any) => TrackMessage(
  type: any.one(TrackTypeMessage.values),
  id: any.text(),
  label: any.text(),
  language: any.maybe(any.text()),
  codec: any.maybe(any.text()),
  width: any.maybe(any.number()),
  height: any.maybe(any.number()),
  frameRate: any.maybe(any.real()),
  bitrate: any.maybe(any.number()),
  channels: any.maybe(any.number()),
  hdr: any.maybe(any.text()),
  flags: [
    for (final flag in TrackFlagMessage.values)
      if (any.flag()) flag,
  ],
  selected: any.flag(),
);

CueMessage _cue(_Values any) {
  final spans = [_span(any), _span(any)];
  // Its id, its start and its end stay on the native side.
  any
    ..number()
    ..real()
    ..real();
  return CueMessage(
    spans: spans,
    placement: any.one(CuePlacementMessage.values),
  );
}

CueSpanMessage _span(_Values any) => CueSpanMessage(
  text: any.text(),
  textArgb: any.maybe(0xFF000000 + any.number()),
  bold: any.flag(),
  italic: any.flag(),
  underline: any.flag(),
);

StatsMessage _stats(int round) {
  final any = _Values(round);
  return StatsMessage(
    route: any.maybe(any.one(_routes)) ?? '',
    droppedFrames: any.number(),
    renderedFrames: any.maybe(any.number()),
    videoDecoder: any.maybe(any.text()),
    audioDecoder: any.maybe(any.text()),
    hardwareVideo: any.maybe(any.flag()),
    videoBitrate: any.maybe(any.number()),
    audioBitrate: any.maybe(any.number()),
    bufferedBytes: any.maybe(any.number()),
    extra: {any.text(): any.text()},
  );
}

/// Its fields are counted in their order, so [said] only gives their types.
CapabilitiesMessage _capabilities(int round, CapabilitiesMessage said) {
  final any = _Values(round);
  return CapabilitiesMessage.decode([
    for (final field in said.encode() as List<Object?>)
      switch (field) {
        String() => any.text(),
        bool() => any.flag(),
        double() => any.real(),
        int() || null => any.maybe(any.number()),
        HeaderSupportMessage() => any.one(HeaderSupportMessage.values),
        VideoSelectionMessage() => any.one(VideoSelectionMessage.values),
        List<DecoderModeMessage>() => [any.one(DecoderModeMessage.values)],
        List<VideoFitMessage>() => [any.one(VideoFitMessage.values)],
        // Dart styles the text.
        List<SubtitleStyleFieldMessage>() => <SubtitleStyleFieldMessage>[],
        _ => fail('An unknown type of field: $field'),
      },
  ]);
}

/// A request, and the fields of the native one by their names there.
(OpenRequest, Map<String, Object?>) _request(int round) {
  final any = _Values(round);
  SubtitleMessage subtitle() => SubtitleMessage(
    uri: 'http://media.test/${any.number()}.srt',
    headers: {any.text(): any.text()},
    language: any.maybe(any.text()),
    label: any.maybe(any.text()),
    charset: any.maybe(any.text()),
    mimeType: any.maybe(any.text()),
  );
  final source = SourceMessage(
    kind: any.one(SourceKindMessage.values),
    uri: 'http://media.test/${any.number()}.mkv',
    mediaType: any.one(MediaTypeMessage.values),
    headers: {any.text(): any.text()},
    clearKeys: {any.text(): any.text()},
    drm: any.one(DrmSchemeMessage.values),
    licenseUri: any.text(),
    licenseHeaders: {any.text(): any.text()},
    subtitles: [subtitle(), subtitle()],
    interceptorHandle: any.text(),
    isLiveHint: any.maybe(any.flag()),
    isKnownFilm: any.flag(),
  );
  final budget = BudgetMessage(
    maxBytes: any.number(),
    minBufferMs: any.number(),
    maxBufferMs: any.number(),
    startBufferMs: any.number(),
    afterRebufferMs: any.number(),
    backBufferMs: any.number(),
    diskCacheBytes: any.number(),
  );
  final preferences = TrackPreferencesMessage(
    audioLanguages: [any.text(), any.text()],
    subtitleLanguages: [any.text()],
    subtitles: any.one(SubtitleSelectionMessage.values),
    avoidCommentary: any.flag(),
    maxVideoHeight: any.maybe(any.number()),
  );
  final metadata = MediaMetadataMessage(
    title: any.text(),
    subtitle: any.maybe(any.text()),
    artworkUri: any.maybe('http://media.test/${any.number()}.jpg'),
    durationMs: any.maybe(any.number()),
    hasNext: any.flag(),
    hasPrevious: any.flag(),
    canSeek: any.flag(),
  );
  final request = OpenRequest(
    openId: any.number(),
    source: source,
    autoPlay: any.flag(),
    budget: budget,
    preferences: preferences,
    startMs: any.maybe(any.number()),
    metadata: any.maybe(metadata),
    liveTargetOffsetMs: any.maybe(any.number()),
    keepPicture: any.flag(),
  );
  return (
    request,
    {
      'source': {
        'kind': source.kind.name,
        'url': source.uri,
        'mediaType': source.mediaType.name,
        'headers': source.headers,
        'clearKeys': source.clearKeys,
        'drm': source.drm.name,
        'subtitles': [
          for (final it in source.subtitles)
            {
              'url': it.uri,
              'headers': it.headers,
              'language': it.language,
              'label': it.label,
              'charset': it.charset,
              'mimeType': it.mimeType,
            },
        ],
        'isLiveHint': source.isLiveHint,
        'isKnownFilm': source.isKnownFilm,
      },
      'autoPlay': request.autoPlay,
      'budget': {
        'maxBytes': budget.maxBytes,
        'minBufferMs': budget.minBufferMs,
        'maxBufferMs': budget.maxBufferMs,
        'startBufferMs': budget.startBufferMs,
        'afterRebufferMs': budget.afterRebufferMs,
        'backBufferMs': budget.backBufferMs,
        'diskCacheBytes': budget.diskCacheBytes,
      },
      'preferences': {
        'audioLanguages': preferences.audioLanguages,
        'subtitleLanguages': preferences.subtitleLanguages,
        'subtitles': preferences.subtitles.name,
        'avoidCommentary': preferences.avoidCommentary,
        'maxVideoHeight': preferences.maxVideoHeight,
      },
      'startMs': request.startMs,
      'metadata': any.maybe({
        'title': metadata.title,
        'subtitle': metadata.subtitle,
        'artworkUrl': metadata.artworkUri,
        'durationMs': metadata.durationMs,
        'hasNext': metadata.hasNext,
        'hasPrevious': metadata.hasPrevious,
        'canSeek': metadata.canSeek,
      }),
      'liveTargetOffsetMs': request.liveTargetOffsetMs,
    },
  );
}

(OptionsMessage, Map<String, Object?>) _options(int round) {
  final any = _Values(round);
  final compressor = CompressorMessage(
    thresholdDb: any.real(),
    ratio: any.real(),
    attackMs: any.real(),
    releaseMs: any.real(),
    makeupDb: any.real(),
  );
  final options = OptionsMessage(
    decoderMode: any.one(DecoderModeMessage.values),
    // Android's: nothing here can use these five.
    passthrough: any.one(PassthroughModeMessage.values),
    tunneling: any.flag(),
    frameRateMatching: any.one(FrameRateMatchingMessage.values),
    toneMapping: any.one(ToneMappingMessage.values),
    dohAddresses: [any.text()],
    deinterlace: any.one(DeinterlaceModeMessage.values),
    seekPreviews: any.flag(),
    compressor: any.maybe(compressor),
  );
  return (
    options,
    {
      'decoderMode': options.decoderMode.name,
      'deinterlace': options.deinterlace.name,
      'compressor': any.maybe({
        'thresholdDb': compressor.thresholdDb,
        'ratio': compressor.ratio,
        'attackMs': compressor.attackMs,
        'releaseMs': compressor.releaseMs,
        'makeupDb': compressor.makeupDb,
      }),
      'seekPreviews': options.seekPreviews,
    },
  );
}
