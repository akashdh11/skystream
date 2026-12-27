import 'package:flutter_test/flutter_test.dart';
import 'package:sky_player_platform_interface/pigeon.dart';
import 'package:sky_player_platform_interface/sky_player_platform_interface.dart';

import 'messages.dart';

void main() {
  test('each enum has the names of its message, in the same order', () {
    final pairs = <(List<Enum>, List<Enum>)>[
      (MediaType.values, MediaTypeMessage.values),
      (DrmScheme.values, DrmSchemeMessage.values),
      (SubtitleSelection.values, SubtitleSelectionMessage.values),
      (DecoderMode.values, DecoderModeMessage.values),
      (PassthroughMode.values, PassthroughModeMessage.values),
      (FrameRateMatching.values, FrameRateMatchingMessage.values),
      (ToneMapping.values, ToneMappingMessage.values),
      (DeinterlaceMode.values, DeinterlaceModeMessage.values),
      (SubtitleEdge.values, SubtitleEdgeMessage.values),
      (SubtitleAlignment.values, SubtitleAlignmentMessage.values),
      (AssRendering.values, AssRenderingMessage.values),
      (CuePlacement.values, CuePlacementMessage.values),
      (TrackType.values, TrackTypeMessage.values),
      (TrackFlag.values, TrackFlagMessage.values),
      (PlaybackState.values, PlaybackStateMessage.values),
      (FailureKind.values, FailureKindMessage.values),
      (RemoteAction.values, RemoteActionMessage.values),
      (HeaderSupport.values, HeaderSupportMessage.values),
      (VideoSelection.values, VideoSelectionMessage.values),
      (VideoFit.values, VideoFitMessage.values),
      (SubtitleStyleField.values, SubtitleStyleFieldMessage.values),
    ];
    for (final (port, message) in pairs) {
      expect(
        message.map((v) => v.name),
        port.map((v) => v.name),
        reason: '${port.first.runtimeType}',
      );
    }
  });

  test('a remote source becomes a message with every field', () {
    final source = RemoteSource(
      uri: Uri.parse('https://a/m.mpd'),
      mediaType: MediaType.dash,
      headers: const {'Referer': 'https://a/'},
      clearKeys: const {'k1': 'v1', 'k2': 'v2'},
      drm: DrmScheme.clearKey,
      licenseUri: Uri.parse('https://a/licence'),
      licenseHeaders: const {'X-Any': '1'},
      subtitles: [
        ExternalSubtitle(
          uri: Uri.parse('https://a/en.srt'),
          language: 'en',
          label: 'English',
          headers: const {'Cookie': 'a=1'},
          charset: 'utf-8',
          mimeType: 'application/x-subrip',
        ),
      ],
      interceptorHandle: 'cs3:9',
      isLiveHint: true,
      isKnownFilm: true,
    );
    expect(
      sourceToMessage(source),
      SourceMessage(
        kind: SourceKindMessage.remote,
        uri: 'https://a/m.mpd',
        mediaType: MediaTypeMessage.dash,
        headers: {'Referer': 'https://a/'},
        clearKeys: {'k1': 'v1', 'k2': 'v2'},
        drm: DrmSchemeMessage.clearKey,
        licenseUri: 'https://a/licence',
        licenseHeaders: {'X-Any': '1'},
        subtitles: [
          SubtitleMessage(
            uri: 'https://a/en.srt',
            language: 'en',
            label: 'English',
            headers: {'Cookie': 'a=1'},
            charset: 'utf-8',
            mimeType: 'application/x-subrip',
          ),
        ],
        interceptorHandle: 'cs3:9',
        isLiveHint: true,
        isKnownFilm: true,
      ),
    );
  });

  test('a torrent and a file have an address, subtitles and no more', () {
    final subtitles = [ExternalSubtitle(uri: Uri.parse('file:///en.srt'))];
    SourceMessage plain(SourceKindMessage kind, String uri) => SourceMessage(
      kind: kind,
      uri: uri,
      mediaType: MediaTypeMessage.progressive,
      headers: {},
      clearKeys: {},
      drm: DrmSchemeMessage.none,
      licenseHeaders: {},
      subtitles: [SubtitleMessage(uri: 'file:///en.srt', headers: {})],
      isKnownFilm: false,
    );
    const stream = 'http://127.0.0.1:8090/s';
    expect(
      sourceToMessage(TorrentSource(Uri.parse(stream), subtitles: subtitles)),
      plain(SourceKindMessage.torrent, stream),
    );
    const file = 'content://media/a%20b.mkv';
    expect(
      sourceToMessage(LocalSource(Uri.parse(file), subtitles: subtitles)),
      plain(SourceKindMessage.local, file),
    );
  });

  test('a budget becomes milliseconds and bytes', () {
    expect(
      budgetToMessage(
        const BufferBudget(
          maxBytes: 64 << 20,
          minBuffer: Duration(seconds: 15),
          maxBuffer: Duration(seconds: 180),
          startBuffer: Duration(seconds: 1),
          afterRebuffer: Duration(seconds: 3),
          backBuffer: Duration(seconds: 30),
          diskCacheBytes: 256 << 20,
        ),
      ),
      BudgetMessage(
        maxBytes: 64 << 20,
        minBufferMs: 15000,
        maxBufferMs: 180000,
        startBufferMs: 1000,
        afterRebufferMs: 3000,
        backBufferMs: 30000,
        diskCacheBytes: 256 << 20,
      ),
    );
  });

  test('preferences and metadata keep their values', () {
    expect(
      preferencesToMessage(
        const TrackPreferences(
          audioLanguages: ['hi'],
          subtitleLanguages: ['en', 'kn'],
          subtitles: SubtitleSelection.forcedOnly,
          avoidCommentary: false,
          maxVideoHeight: 720,
        ),
      ),
      TrackPreferencesMessage(
        audioLanguages: ['hi'],
        subtitleLanguages: ['en', 'kn'],
        subtitles: SubtitleSelectionMessage.forcedOnly,
        avoidCommentary: false,
        maxVideoHeight: 720,
      ),
    );
    expect(metadataToMessage(null), isNull);
    expect(
      metadataToMessage(
        MediaMetadata(
          title: 'Episode 1',
          subtitle: 'A series',
          artwork: Uri.parse('https://a/1.jpg'),
          duration: const Duration(minutes: 40),
          hasNext: true,
          canSeek: false,
        ),
      ),
      MediaMetadataMessage(
        title: 'Episode 1',
        subtitle: 'A series',
        artworkUri: 'https://a/1.jpg',
        durationMs: 2400000,
        hasNext: true,
        hasPrevious: false,
        canSeek: false,
      ),
    );
    final plain = metadataToMessage(const MediaMetadata(title: 'A film'));
    expect(plain?.canSeek, isTrue);
  });

  test('options keep their values', () {
    expect(
      optionsToMessage(
        EngineOptions(
          decoderMode: DecoderMode.hwPreferHwAudio,
          passthrough: PassthroughMode.off,
          tunneling: true,
          frameRateMatching: FrameRateMatching.always,
          toneMapping: ToneMapping.bt2446a,
          deinterlace: DeinterlaceMode.on,
          compressor: const AudioCompressor(
            thresholdDb: -1,
            ratio: 2,
            attackMs: 3,
            releaseMs: 4,
            makeupDb: 5,
          ),
          dohUrl: Uri.parse('https://dns/query'),
          dohAddresses: const ['192.0.2.1', '2001:db8::1'],
          seekPreviews: true,
        ),
      ),
      OptionsMessage(
        decoderMode: DecoderModeMessage.hwPreferHwAudio,
        passthrough: PassthroughModeMessage.off,
        tunneling: true,
        frameRateMatching: FrameRateMatchingMessage.always,
        toneMapping: ToneMappingMessage.bt2446a,
        deinterlace: DeinterlaceModeMessage.on,
        compressor: CompressorMessage(
          thresholdDb: -1,
          ratio: 2,
          attackMs: 3,
          releaseMs: 4,
          makeupDb: 5,
        ),
        dohUrl: 'https://dns/query',
        dohAddresses: ['192.0.2.1', '2001:db8::1'],
        seekPreviews: true,
      ),
    );
    final plain = optionsToMessage(const EngineOptions());
    expect(plain.compressor, isNull);
    expect(plain.dohAddresses, isEmpty);
    expect(plain.seekPreviews, isFalse);
  });

  test('a subtitle style keeps its values', () {
    expect(
      styleToMessage(
        const SubtitleStyle(
          fontFamily: 'serif',
          fontScale: 1.5,
          bold: true,
          textArgb: 0xFF010101,
          edge: SubtitleEdge.dropShadow,
          edgeArgb: 0xFF020202,
          edgeSize: 3,
          backgroundArgb: 0xFF030303,
          backgroundRadius: 4,
          windowArgb: 0xFF040404,
          alignment: SubtitleAlignment.left,
          bottomOffsetFraction: 0.2,
          assRendering: AssRendering.appStyle,
        ),
      ),
      SubtitleStyleMessage(
        fontFamily: 'serif',
        fontScale: 1.5,
        bold: true,
        italic: false,
        textArgb: 0xFF010101,
        edge: SubtitleEdgeMessage.dropShadow,
        edgeArgb: 0xFF020202,
        edgeSize: 3,
        backgroundArgb: 0xFF030303,
        backgroundRadius: 4,
        windowArgb: 0xFF040404,
        alignment: SubtitleAlignmentMessage.left,
        bottomOffsetFraction: 0.2,
        assRendering: AssRenderingMessage.appStyle,
      ),
    );
    final plain = styleToMessage(const SubtitleStyle(italic: true));
    expect(plain.alignment, isNull);
    expect(plain.bold, isFalse);
    expect(plain.italic, isTrue);
  });

  test('every capability of the message reaches the flag of its name', () {
    final base = capabilitiesMessage().encode() as List<Object?>;
    List<Object?> flagsOf(List<Object?> message) =>
        // It is there to be compared with, not to be read by an engine.
        // ignore: invalid_use_of_protected_member
        capabilitiesFromMessage(CapabilitiesMessage.decode(message)).fields;

    // Both lists have the port's order. The two flags of a desktop engine come
    // last, and only the port has them.
    expect(flagsOf(base), hasLength(base.length + 2));
    for (var i = 0; i < base.length; i++) {
      final changed = [...base]..[i] = _another(base[i]);
      final before = flagsOf(base);
      final after = flagsOf(changed);
      expect(
        [
          for (var j = 0; j < after.length; j++)
            if ('${after[j]}' != '${before[j]}') j,
        ],
        [i],
        reason: 'field $i of the message',
      );
    }
  });

  test('the longest audio delay is told in milliseconds, or not at all', () {
    final message = capabilitiesMessage();
    expect(capabilitiesFromMessage(message).audioDelayMost, isNull);
    message.audioDelayMostMs = 2000;
    expect(
      capabilitiesFromMessage(message).audioDelayMost,
      const Duration(seconds: 2),
    );
  });

  test('a track keeps its values', () {
    expect(
      trackFromMessage(
        TrackMessage(
          type: TrackTypeMessage.video,
          id: 'v:0:1',
          label: '1080p',
          flags: [TrackFlagMessage.isDefault, TrackFlagMessage.external],
          selected: true,
          language: 'en',
          codec: 'hvc1',
          width: 1920,
          height: 1080,
          frameRate: 23.976,
          bitrate: 6000000,
          channels: 6,
          hdr: 'hdr10',
        ),
      ),
      const TrackInfo(
        ref: TrackRef(TrackType.video, 'v:0:1'),
        label: '1080p',
        flags: {TrackFlag.isDefault, TrackFlag.external},
        selected: true,
        language: 'en',
        codec: 'hvc1',
        width: 1920,
        height: 1080,
        frameRate: 23.976,
        bitrate: 6000000,
        channels: 6,
        hdr: 'hdr10',
      ),
    );
  });

  test('a snapshot message becomes a clock anchored at the given time', () {
    expect(
      snapshotFromMessage(
        SnapshotMessage(
          openId: 1,
          seekId: 0,
          state: PlaybackStateMessage.ready,
          paused: true,
          positionMs: 42000,
          playing: true,
          rate: 1.25,
          durationMs: 2400000,
          bufferedMs: 60000,
          isSeekable: true,
          isLive: true,
          atLiveEdge: true,
          volume: 0.5,
          route: 'media3',
          seekableStartMs: 1000,
          seekableEndMs: 2000,
          liveOffsetMs: 3000,
          videoWidth: 1920,
          videoHeight: 1080,
          bufferedFromMs: 30000,
          isDormant: true,
        ),
        nowMicros: 7000000,
      ),
      const PlayerSnapshot(
        state: PlaybackState.ready,
        paused: true,
        clock: PlaybackClock(
          anchor: Duration(seconds: 42),
          anchorMicros: 7000000,
          rate: 1.25,
          playing: true,
        ),
        duration: Duration(minutes: 40),
        buffered: Duration(minutes: 1),
        bufferedFrom: Duration(seconds: 30),
        isDormant: true,
        isSeekable: true,
        isLive: true,
        atLiveEdge: true,
        volume: 0.5,
        route: 'media3',
        seekableStart: Duration(seconds: 1),
        seekableEnd: Duration(seconds: 2),
        liveOffset: Duration(seconds: 3),
        videoWidth: 1920,
        videoHeight: 1080,
      ),
    );
  });

  test('each flag of a snapshot message reaches the flag of its name', () {
    final flags =
        <(void Function(SnapshotMessage), bool Function(PlayerSnapshot))>[
          ((message) => message.paused = true, (snapshot) => snapshot.paused),
          (
            (message) => message.playing = true,
            (snapshot) => snapshot.clock.playing,
          ),
          (
            (message) => message.isSeekable = true,
            (snapshot) => snapshot.isSeekable,
          ),
          ((message) => message.isLive = true, (snapshot) => snapshot.isLive),
          (
            (message) => message.atLiveEdge = true,
            (snapshot) => snapshot.atLiveEdge,
          ),
          (
            (message) => message.isDormant = true,
            (snapshot) => snapshot.isDormant,
          ),
        ];
    for (final (set, _) in flags) {
      final message = snapshotMessage(
        openId: 1,
        playing: false,
        isSeekable: false,
      );
      set(message);
      final snapshot = snapshotFromMessage(message, nowMicros: 0);
      expect(
        [for (final (_, get) in flags) get(snapshot)],
        [for (final (other, _) in flags) identical(other, set)],
      );
    }
  });

  test('a cue keeps its text, its styles and its place', () {
    CueSpanMessage span(
      String text, {
      bool bold = false,
      bool italic = false,
      bool underline = false,
      int? textArgb,
    }) => CueSpanMessage(
      text: text,
      bold: bold,
      italic: italic,
      underline: underline,
      textArgb: textArgb,
    );
    expect(
      cueFromMessage(
        CueMessage(
          spans: [
            span('a', bold: true),
            span('b', italic: true),
            span('c', underline: true),
            span('d', textArgb: 0xFF010203),
          ],
          placement: CuePlacementMessage.top,
        ),
      ),
      const TextCue([
        CueSpan('a', bold: true),
        CueSpan('b', italic: true),
        CueSpan('c', underline: true),
        CueSpan('d', textArgb: 0xFF010203),
      ], placement: CuePlacement.top),
    );
  });

  test('each kind of event message becomes its event', () {
    final hi = CueMessage(
      spans: [
        CueSpanMessage(
          text: 'Hi',
          bold: false,
          italic: false,
          underline: false,
        ),
      ],
      placement: CuePlacementMessage.bottom,
    );
    const hiHere = TextCue([CueSpan('Hi')]);
    final expected = <EventMessage, PlayerEvent>{
      EventMessage(
        openId: 1,
        kind: EventKindMessage.failed,
        failureKind: FailureKindMessage.expired,
        message: 'HTTP 403',
        recoverable: true,
        httpStatus: 403,
      ): const Failed(
        kind: FailureKind.expired,
        message: 'HTTP 403',
        recoverable: true,
        httpStatus: 403,
      ),
      EventMessage(
        openId: 1,
        kind: EventKindMessage.tracksChanged,
        tracks: [trackMessage('a:0:0', 'Hindi')],
      ): const TracksChanged([
        TrackInfo(ref: TrackRef(TrackType.audio, 'a:0:0'), label: 'Hindi'),
      ]),
      EventMessage(
        openId: 1,
        kind: EventKindMessage.videoSizeChanged,
        width: 1920,
        height: 800,
      ): const VideoSizeChanged(
        1920,
        800,
      ),
      EventMessage(openId: 1, kind: EventKindMessage.cuesChanged, cues: [hi]):
          const CuesChanged([hiHere]),
      EventMessage(
        openId: 1,
        kind: EventKindMessage.cuesChanged,
        cues: [],
        secondaryCues: [hi],
      ): const CuesChanged(
        [],
        secondaryCues: [hiHere],
      ),
      EventMessage(
        openId: 1,
        kind: EventKindMessage.decoderSelected,
        decoderTrackType: TrackTypeMessage.video,
        decoderName: 'c2.hevc',
        decoderHardware: true,
      ): const DecoderSelected(
        type: TrackType.video,
        name: 'c2.hevc',
        hardware: true,
      ),
      EventMessage(
        openId: 1,
        kind: EventKindMessage.pipChanged,
        pipActive: true,
      ): const PipChanged(
        true,
      ),
      EventMessage(
        openId: 1,
        kind: EventKindMessage.remoteCommand,
        remoteAction: RemoteActionMessage.seekTo,
        remotePositionMs: 5000,
        remoteHandled: true,
      ): const RemoteCommand(
        RemoteAction.seekTo,
        position: Duration(seconds: 5),
        handled: true,
      ),
      EventMessage(
        openId: 1,
        kind: EventKindMessage.capabilitiesChanged,
        capabilities: capabilitiesMessage(),
      ): const CapabilitiesChanged(
        EngineCapabilities(name: 'native', decoderModes: {}, videoFits: {}),
      ),
      EventMessage(openId: 1, kind: EventKindMessage.soundMissing):
          const SoundMissing(),
    };
    expect(
      expected.keys.map((m) => m.kind).toSet(),
      EventKindMessage.values.toSet(),
    );
    for (final MapEntry(key: message, value: event) in expected.entries) {
      expect(eventFromMessage(message), event);
    }
  });

  test('a failure gets through whatever its message lacks', () {
    expect(
      eventFromMessage(EventMessage(openId: 1, kind: EventKindMessage.failed)),
      const Failed(kind: FailureKind.unknown, message: ''),
    );
  });

  test('a failure names no address, whatever the player wrote', () {
    final event = eventFromMessage(
      EventMessage(
        openId: 1,
        kind: EventKindMessage.failed,
        message: 'Unable to connect to https://a.example/t0ken/1.ts',
      ),
    );
    expect((event as Failed).message, 'Unable to connect to https://…');
  });

  test('stats keep their values', () {
    expect(
      statsFromMessage(
        StatsMessage(
          droppedFrames: 3,
          route: 'media3',
          extra: {'a': 'b'},
          videoDecoder: 'v',
          audioDecoder: 'a',
          hardwareVideo: true,
          videoBitrate: 1,
          audioBitrate: 2,
          bufferedBytes: 4,
          renderedFrames: 5,
        ),
      ),
      const PlaybackStats(
        droppedFrames: 3,
        route: 'media3',
        extra: {'a': 'b'},
        videoDecoder: 'v',
        audioDecoder: 'a',
        hardwareVideo: true,
        videoBitrate: 1,
        audioBitrate: 2,
        bufferedBytes: 4,
        renderedFrames: 5,
      ),
    );
  });
}

/// Another value than [value], of the type its field has.
Object _another(Object? value) => switch (value) {
  bool() => !value,
  double() => value + 1,
  String() => '$value!',
  HeaderSupportMessage() => HeaderSupportMessage.all,
  VideoSelectionMessage() => VideoSelectionMessage.cap,
  List<DecoderModeMessage>() => [DecoderModeMessage.hwOnly],
  List<VideoFitMessage>() => [VideoFitMessage.crop],
  List<SubtitleStyleFieldMessage>() => [SubtitleStyleFieldMessage.bold],
  // The one number that may be missing, `audioDelayMostMs`.
  null => 2000,
  _ => throw ArgumentError.value(value, 'value', 'has no other value here'),
};
