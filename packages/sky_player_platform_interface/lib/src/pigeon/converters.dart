import '../addresses.dart';
import '../buffer_budget.dart';
import '../capabilities.dart';
import '../clock.dart';
import '../events.dart';
import '../options.dart';
import '../playback_source.dart';
import '../snapshot.dart';
import '../stats.dart';
import '../subtitles.dart';
import '../tracks.dart';
import 'messages.g.dart';

// The port's types as the bridge's messages, and back. An enum becomes the one of
// the same name on the other side; a test keeps each pair alike.

SourceMessage sourceToMessage(PlaybackSource source) {
  final subtitles = source.subtitles.map(subtitleToMessage).toList();
  SourceMessage plain(SourceKindMessage kind, Uri uri) => SourceMessage(
    kind: kind,
    uri: '$uri',
    mediaType: MediaTypeMessage.progressive,
    headers: const {},
    clearKeys: const {},
    drm: DrmSchemeMessage.none,
    licenseHeaders: const {},
    subtitles: subtitles,
    isKnownFilm: false,
  );
  return switch (source) {
    TorrentSource(:final streamUri) => plain(
      SourceKindMessage.torrent,
      streamUri,
    ),
    LocalSource(:final uri) => plain(SourceKindMessage.local, uri),
    RemoteSource() => SourceMessage(
      kind: SourceKindMessage.remote,
      uri: '${source.uri}',
      mediaType: _same(source.mediaType, MediaTypeMessage.values),
      headers: source.headers,
      clearKeys: source.clearKeys,
      drm: _same(source.drm, DrmSchemeMessage.values),
      licenseUri: source.licenseUri?.toString(),
      licenseHeaders: source.licenseHeaders,
      subtitles: subtitles,
      interceptorHandle: source.interceptorHandle,
      isLiveHint: source.isLiveHint,
      isKnownFilm: source.isKnownFilm,
    ),
  };
}

SubtitleMessage subtitleToMessage(ExternalSubtitle subtitle) => SubtitleMessage(
  uri: '${subtitle.uri}',
  headers: subtitle.headers,
  language: subtitle.language,
  label: subtitle.label,
  charset: subtitle.charset,
  mimeType: subtitle.mimeType,
);

BudgetMessage budgetToMessage(BufferBudget budget) => BudgetMessage(
  maxBytes: budget.maxBytes,
  minBufferMs: budget.minBuffer.inMilliseconds,
  maxBufferMs: budget.maxBuffer.inMilliseconds,
  startBufferMs: budget.startBuffer.inMilliseconds,
  afterRebufferMs: budget.afterRebuffer.inMilliseconds,
  backBufferMs: budget.backBuffer.inMilliseconds,
  diskCacheBytes: budget.diskCacheBytes,
);

TrackPreferencesMessage preferencesToMessage(TrackPreferences preferences) =>
    TrackPreferencesMessage(
      audioLanguages: preferences.audioLanguages,
      subtitleLanguages: preferences.subtitleLanguages,
      subtitles: _same(preferences.subtitles, SubtitleSelectionMessage.values),
      avoidCommentary: preferences.avoidCommentary,
      maxVideoHeight: preferences.maxVideoHeight,
    );

MediaMetadataMessage? metadataToMessage(MediaMetadata? metadata) =>
    metadata == null
    ? null
    : MediaMetadataMessage(
        title: metadata.title,
        subtitle: metadata.subtitle,
        artworkUri: metadata.artwork?.toString(),
        durationMs: metadata.duration?.inMilliseconds,
        hasNext: metadata.hasNext,
        hasPrevious: metadata.hasPrevious,
        canSeek: metadata.canSeek,
      );

OptionsMessage optionsToMessage(EngineOptions options) {
  final compressor = options.compressor;
  return OptionsMessage(
    decoderMode: _same(options.decoderMode, DecoderModeMessage.values),
    passthrough: _same(options.passthrough, PassthroughModeMessage.values),
    tunneling: options.tunneling,
    frameRateMatching: _same(
      options.frameRateMatching,
      FrameRateMatchingMessage.values,
    ),
    toneMapping: _same(options.toneMapping, ToneMappingMessage.values),
    deinterlace: _same(options.deinterlace, DeinterlaceModeMessage.values),
    seekPreviews: options.seekPreviews,
    compressor: compressor == null
        ? null
        : CompressorMessage(
            thresholdDb: compressor.thresholdDb,
            ratio: compressor.ratio,
            attackMs: compressor.attackMs,
            releaseMs: compressor.releaseMs,
            makeupDb: compressor.makeupDb,
          ),
    dohUrl: options.dohUrl?.toString(),
    dohAddresses: options.dohAddresses,
  );
}

SubtitleStyleMessage styleToMessage(SubtitleStyle style) {
  final alignment = style.alignment;
  return SubtitleStyleMessage(
    fontFamily: style.fontFamily,
    fontScale: style.fontScale,
    bold: style.bold,
    italic: style.italic,
    textArgb: style.textArgb,
    edge: _same(style.edge, SubtitleEdgeMessage.values),
    edgeArgb: style.edgeArgb,
    edgeSize: style.edgeSize,
    backgroundArgb: style.backgroundArgb,
    backgroundRadius: style.backgroundRadius,
    windowArgb: style.windowArgb,
    alignment: alignment == null
        ? null
        : _same(alignment, SubtitleAlignmentMessage.values),
    bottomOffsetFraction: style.bottomOffsetFraction,
    assRendering: _same(style.assRendering, AssRenderingMessage.values),
  );
}

/// No engine behind the bridge draws the controls or owns a window, so neither
/// flag has a message field.
EngineCapabilities capabilitiesFromMessage(CapabilitiesMessage message) =>
    EngineCapabilities(
      name: message.name,
      hls: message.hls,
      dash: message.dash,
      dashLive: message.dashLive,
      dashMultiPeriod: message.dashMultiPeriod,
      clearKey: message.clearKey,
      clearKeyMultiKey: message.clearKeyMultiKey,
      widevine: message.widevine,
      headers: _same(message.headers, HeaderSupport.values),
      videoInterceptor: message.videoInterceptor,
      dnsOverHttps: message.dnsOverHttps,
      serverCookies: message.serverCookies,
      authorizationStays: message.authorizationStays,
      byteBudget: message.byteBudget,
      backBuffer: message.backBuffer,
      diskCache: message.diskCache,
      adaptiveBitrate: message.adaptiveBitrate,
      videoSelection: _same(message.videoSelection, VideoSelection.values),
      preload: message.preload,
      seekPreviews: message.seekPreviews,
      scrubbing: message.scrubbing,
      frameStep: message.frameStep,
      liveEdgeSeek: message.liveEdgeSeek,
      dvrWindow: message.dvrWindow,
      minRate: message.minRate,
      maxRate: message.maxRate,
      maxVolume: message.maxVolume,
      audioDelay: message.audioDelay,
      audioDelayMost: _milliseconds(message.audioDelayMostMs),
      audioPassthrough: message.audioPassthrough,
      audioCompressor: message.audioCompressor,
      decoderModes: _sameSet(message.decoderModes, DecoderMode.values),
      tunneling: message.tunneling,
      frameRateMatching: message.frameRateMatching,
      toneMapping: message.toneMapping,
      deinterlace: message.deinterlace,
      hdrOutput: message.hdrOutput,
      videoFits: _sameSet(message.videoFits, VideoFit.values),
      videoTransform: message.videoTransform,
      rendersTextSubtitles: message.rendersTextSubtitles,
      externalSubtitles: message.externalSubtitles,
      externalSubtitlesWithoutReload: message.externalSubtitlesWithoutReload,
      subtitleStyleFields: _sameSet(
        message.subtitleStyleFields,
        SubtitleStyleField.values,
      ),
      assStyleOverride: message.assStyleOverride,
      subtitleDelay: message.subtitleDelay,
      embeddedSubtitleDelay: message.embeddedSubtitleDelay,
      subtitleEncoding: message.subtitleEncoding,
      secondarySubtitles: message.secondarySubtitles,
      pip: message.pip,
      backgroundAudio: message.backgroundAudio,
      mediaSession: message.mediaSession,
      stats: message.stats,
      keepsPicture: message.keepsPicture,
    );

TrackInfo trackFromMessage(TrackMessage message) => TrackInfo(
  ref: TrackRef(_same(message.type, TrackType.values), message.id),
  label: message.label,
  language: message.language,
  codec: message.codec,
  width: message.width,
  height: message.height,
  frameRate: message.frameRate,
  bitrate: message.bitrate,
  channels: message.channels,
  hdr: message.hdr,
  flags: _sameSet(message.flags, TrackFlag.values),
  selected: message.selected,
);

TextCue cueFromMessage(CueMessage message) => TextCue([
  for (final span in message.spans)
    CueSpan(
      span.text,
      bold: span.bold,
      italic: span.italic,
      underline: span.underline,
      textArgb: span.textArgb,
    ),
], placement: _same(message.placement, CuePlacement.values));

/// [nowMicros] is `skyMonotonicMicros()` when [message] arrived.
PlayerSnapshot snapshotFromMessage(
  SnapshotMessage message, {
  required int nowMicros,
}) => PlayerSnapshot(
  state: _same(message.state, PlaybackState.values),
  paused: message.paused,
  clock: PlaybackClock(
    anchor: Duration(milliseconds: message.positionMs),
    anchorMicros: nowMicros,
    rate: message.rate,
    playing: message.playing,
  ),
  duration: Duration(milliseconds: message.durationMs),
  buffered: Duration(milliseconds: message.bufferedMs),
  bufferedFrom: _milliseconds(message.bufferedFromMs),
  isSeekable: message.isSeekable,
  isLive: message.isLive,
  seekableStart: _milliseconds(message.seekableStartMs),
  seekableEnd: _milliseconds(message.seekableEndMs),
  atLiveEdge: message.atLiveEdge,
  liveOffset: _milliseconds(message.liveOffsetMs),
  videoWidth: message.videoWidth,
  videoHeight: message.videoHeight,
  volume: message.volume,
  route: message.route,
  isDormant: message.isDormant ?? false,
);

/// Throws when [message] lacks a field its kind needs, but for a failure: that
/// one has to reach the viewer whatever it lacks.
PlayerEvent eventFromMessage(EventMessage message) => switch (message.kind) {
  EventKindMessage.failed => Failed(
    kind: _same(
      message.failureKind ?? FailureKindMessage.unknown,
      FailureKind.values,
    ),
    message: withoutAddresses(message.message ?? ''),
    recoverable: message.recoverable ?? false,
    httpStatus: message.httpStatus,
  ),
  EventKindMessage.tracksChanged => TracksChanged(
    List.unmodifiable(message.tracks!.map(trackFromMessage)),
  ),
  EventKindMessage.videoSizeChanged => VideoSizeChanged(
    message.width!,
    message.height!,
  ),
  EventKindMessage.cuesChanged => CuesChanged(
    [...message.cues!.map(cueFromMessage)],
    secondaryCues: [...?message.secondaryCues?.map(cueFromMessage)],
  ),
  EventKindMessage.decoderSelected => DecoderSelected(
    type: _same(message.decoderTrackType!, TrackType.values),
    name: message.decoderName!,
    hardware: message.decoderHardware!,
  ),
  EventKindMessage.pipChanged => PipChanged(message.pipActive!),
  EventKindMessage.remoteCommand => RemoteCommand(
    _same(message.remoteAction!, RemoteAction.values),
    position: _milliseconds(message.remotePositionMs),
    handled: message.remoteHandled!,
  ),
  EventKindMessage.capabilitiesChanged => CapabilitiesChanged(
    capabilitiesFromMessage(message.capabilities!),
  ),
  EventKindMessage.soundMissing => const SoundMissing(),
};

PlaybackStats statsFromMessage(StatsMessage message) => PlaybackStats(
  videoDecoder: message.videoDecoder,
  audioDecoder: message.audioDecoder,
  hardwareVideo: message.hardwareVideo,
  renderedFrames: message.renderedFrames,
  droppedFrames: message.droppedFrames,
  videoBitrate: message.videoBitrate,
  audioBitrate: message.audioBitrate,
  bufferedBytes: message.bufferedBytes,
  route: message.route,
  extra: message.extra,
);

T _same<T extends Enum>(Enum value, List<T> values) =>
    values.byName(value.name);

Set<T> _sameSet<T extends Enum>(List<Enum> given, List<T> values) => {
  for (final value in given) _same(value, values),
};

Duration? _milliseconds(int? value) =>
    value == null ? null : Duration(milliseconds: value);
