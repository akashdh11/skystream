import Foundation
import SkyPlayerCore

// The bridge's messages as the core's values, and back. Every enum goes through a `switch`: a case that is new on
// either side then stops the build.

// MARK: - What Dart asks for

extension SkySource {
  /// Nil for an address that can't be read. A subtitle with such an address is left out.
  init?(_ message: SourceMessage) {
    guard let url = URL(string: message.uri) else { return nil }
    self.init(
      kind: Kind(message.kind), url: url, mediaType: MediaType(message.mediaType), headers: message.headers,
      clearKeys: message.clearKeys, drm: Drm(message.drm), subtitles: message.subtitles.compactMap(SkySubtitle.init),
      isLiveHint: message.isLiveHint, isKnownFilm: message.isKnownFilm)
  }
}

extension SkySource.Kind {
  init(_ message: SourceKindMessage) {
    self =
      switch message {
      case .remote: .remote
      case .torrent: .torrent
      case .local: .local
      }
  }
}

extension SkySource.MediaType {
  init(_ message: MediaTypeMessage) {
    self =
      switch message {
      case .hls: .hls
      case .dash: .dash
      case .progressive: .progressive
      }
  }
}

extension SkySource.Drm {
  init(_ message: DrmSchemeMessage) {
    self =
      switch message {
      case .none: .none
      case .clearKey: .clearKey
      case .widevine: .widevine
      }
  }
}

extension SkySubtitle {
  /// Nil for an address that can't be read.
  init?(_ message: SubtitleMessage) {
    guard let url = URL(string: message.uri) else { return nil }
    self.init(
      url: url, headers: message.headers, language: message.language, label: message.label, charset: message.charset,
      mimeType: message.mimeType)
  }
}

extension SkyBudget {
  init(_ message: BudgetMessage) {
    self.init(
      maxBytes: message.maxBytes, minBufferMs: message.minBufferMs, maxBufferMs: message.maxBufferMs,
      startBufferMs: message.startBufferMs, afterRebufferMs: message.afterRebufferMs,
      backBufferMs: message.backBufferMs, diskCacheBytes: message.diskCacheBytes)
  }
}

extension SkyPreferences {
  init(_ message: TrackPreferencesMessage) {
    self.init(
      audioLanguages: message.audioLanguages, subtitleLanguages: message.subtitleLanguages,
      subtitles: Subtitles(message.subtitles), avoidCommentary: message.avoidCommentary,
      maxVideoHeight: message.maxVideoHeight.map(Int.init))
  }
}

extension SkyPreferences.Subtitles {
  init(_ message: SubtitleSelectionMessage) {
    self =
      switch message {
      case .auto: .auto
      case .off: .off
      case .forcedOnly: .forcedOnly
      }
  }
}

extension SkyMetadata {
  /// An artwork whose address can't be read is none.
  init(_ message: MediaMetadataMessage) {
    self.init(
      title: message.title, subtitle: message.subtitle, artworkUrl: message.artworkUri.flatMap { URL(string: $0) },
      durationMs: message.durationMs, hasNext: message.hasNext, hasPrevious: message.hasPrevious,
      canSeek: message.canSeek)
  }
}

extension SkyOpenRequest {
  /// Nil when the address of the source can't be read.
  init?(_ message: OpenRequest) {
    guard let source = SkySource(message.source) else { return nil }
    self.init(
      source: source, autoPlay: message.autoPlay, budget: SkyBudget(message.budget),
      preferences: SkyPreferences(message.preferences), startMs: message.startMs,
      metadata: message.metadata.map { SkyMetadata($0) }, liveTargetOffsetMs: message.liveTargetOffsetMs,
      keepsPicture: message.keepPicture)
  }
}

extension SkyOptions {
  init(_ message: OptionsMessage) {
    self.init(
      decoderMode: SkyDecoderMode(message.decoderMode), deinterlace: Deinterlace(message.deinterlace),
      compressor: message.compressor.map { SkyCompressor($0) }, seekPreviews: message.seekPreviews)
  }
}

extension SkyOptions.Deinterlace {
  init(_ message: DeinterlaceModeMessage) {
    self =
      switch message {
      case .auto: .auto
      case .on: .on
      case .off: .off
      }
  }
}

extension SkyCompressor {
  init(_ message: CompressorMessage) {
    self.init(
      thresholdDb: message.thresholdDb, ratio: message.ratio, attackMs: message.attackMs,
      releaseMs: message.releaseMs, makeupDb: message.makeupDb)
  }
}

extension SkyDecoderMode {
  init(_ message: DecoderModeMessage) {
    self =
      switch message {
      case .auto: .auto
      case .hwPlusSw: .hwPlusSw
      case .swPlusHw: .swPlusHw
      case .hwOnly: .hwOnly
      case .hwPreferSwAudio: .hwPreferSwAudio
      case .hwPreferHwAudio: .hwPreferHwAudio
      }
  }
}

extension SkyVideoFit {
  init(_ message: VideoFitMessage) {
    self =
      switch message {
      case .fit: .fit
      case .crop: .crop
      case .stretch: .stretch
      case .original: .original
      }
  }
}

extension SkyAssRendering {
  init(_ message: AssRenderingMessage) {
    self =
      switch message {
      case .fileStyle: .fileStyle
      case .appStyle: .appStyle
      }
  }
}

extension SkyTrackType {
  init(_ message: TrackTypeMessage) {
    self =
      switch message {
      case .video: .video
      case .audio: .audio
      case .text: .text
      }
  }
}

// MARK: - What the player says

extension SnapshotMessage {
  init(_ snapshot: SkySnapshot, openId: Int64, seekId: Int64) {
    self.init(
      openId: openId, seekId: seekId, state: PlaybackStateMessage(snapshot.state), paused: snapshot.paused,
      positionMs: snapshot.positionMs, playing: snapshot.playing, rate: snapshot.rate,
      durationMs: snapshot.durationMs, bufferedMs: snapshot.bufferedMs, isSeekable: snapshot.isSeekable,
      isLive: snapshot.isLive, atLiveEdge: snapshot.atLiveEdge, volume: snapshot.volume,
      route: snapshot.route?.rawValue ?? "", seekableStartMs: snapshot.seekableStartMs,
      seekableEndMs: snapshot.seekableEndMs, liveOffsetMs: snapshot.liveOffsetMs,
      videoWidth: snapshot.videoWidth.map(Int64.init), videoHeight: snapshot.videoHeight.map(Int64.init),
      bufferedFromMs: snapshot.bufferedFromMs, isDormant: false)
  }
}

extension PlaybackStateMessage {
  init(_ state: SkyPlaybackState) {
    self =
      switch state {
      case .idle: .idle
      case .opening: .opening
      case .buffering: .buffering
      case .ready: .ready
      case .ended: .ended
      case .failed: .failed
      }
  }
}

extension EventMessage {
  init(_ event: SkyEvent, openId: Int64) {
    switch event {
    case .failed(let failure):
      self.init(
        openId: openId, kind: .failed, failureKind: FailureKindMessage(failure.kind), message: failure.message,
        recoverable: failure.recoverable, httpStatus: failure.httpStatus.map(Int64.init))
    case .tracks(let tracks):
      self.init(openId: openId, kind: .tracksChanged, tracks: tracks.map { TrackMessage($0) })
    case .videoSize(let width, let height):
      self.init(openId: openId, kind: .videoSizeChanged, width: Int64(width), height: Int64(height))
    case .cues(let cues, let second):
      self.init(
        openId: openId, kind: .cuesChanged, cues: cues.map { CueMessage($0) },
        secondaryCues: second?.map { CueMessage($0) })
    case .decoder(let name, let type, let isHardware):
      self.init(
        openId: openId, kind: .decoderSelected, decoderTrackType: TrackTypeMessage(type), decoderName: name,
        decoderHardware: isHardware)
    case .pip(let isActive):
      self.init(openId: openId, kind: .pipChanged, pipActive: isActive)
    case .remote(let command):
      self.init(
        openId: openId, kind: .remoteCommand, remoteAction: RemoteActionMessage(command.action),
        remotePositionMs: command.positionMs, remoteHandled: command.handled)
    case .capabilities(let capabilities):
      self.init(openId: openId, kind: .capabilitiesChanged, capabilities: CapabilitiesMessage(capabilities))
    }
  }
}

extension FailureKindMessage {
  init(_ kind: SkyFailureKind) {
    self =
      switch kind {
      case .source: .source
      case .network: .network
      case .wholeFileOnly: .wholeFileOnly
      case .expired: .expired
      case .decoder: .decoder
      case .drm: .drm
      case .unsupported: .unsupported
      case .unknown: .unknown
      }
  }
}

extension TrackMessage {
  init(_ track: SkyTrack) {
    let flags: [(isSet: Bool, flag: TrackFlagMessage)] = [
      (track.isDefault, .isDefault), (track.forced, .forced), (track.commentary, .commentary),
      (track.hearingImpaired, .hearingImpaired), (track.external, .external),
    ]
    self.init(
      type: TrackTypeMessage(track.type), id: track.id, label: track.label,
      flags: flags.filter(\.isSet).map(\.flag), selected: track.selected, language: track.language,
      codec: track.codec, width: track.width.map(Int64.init), height: track.height.map(Int64.init),
      frameRate: track.frameRate, bitrate: track.bitrate.map(Int64.init), channels: track.channels.map(Int64.init),
      hdr: track.hdr)
  }
}

extension TrackTypeMessage {
  init(_ type: SkyTrackType) {
    self =
      switch type {
      case .video: .video
      case .audio: .audio
      case .text: .text
      }
  }
}

extension CueMessage {
  init(_ cue: SkyCue) {
    let spans = cue.spans.map {
      CueSpanMessage(
        text: $0.text, bold: $0.bold, italic: $0.italic, underline: $0.underline, textArgb: $0.textArgb.map(Int64.init))
    }
    self.init(spans: spans, placement: CuePlacementMessage(cue.placement))
  }
}

extension CuePlacementMessage {
  init(_ placement: SkyCuePlacement) {
    self =
      switch placement {
      case .bottom: .bottom
      case .middle: .middle
      case .top: .top
      }
  }
}

extension RemoteActionMessage {
  init(_ action: SkyRemoteAction) {
    self =
      switch action {
      case .play: .play
      case .pause: .pause
      case .next: .next
      case .previous: .previous
      case .seekForward: .seekForward
      case .seekBackward: .seekBackward
      case .seekTo: .seekTo
      case .stop: .stop
      }
  }
}

extension StatsMessage {
  init(_ stats: SkyStats) {
    self.init(
      droppedFrames: Int64(stats.droppedFrames), route: stats.route?.rawValue ?? "", extra: stats.extra,
      videoDecoder: stats.videoDecoder, audioDecoder: stats.audioDecoder, hardwareVideo: stats.hardwareVideo,
      videoBitrate: stats.videoBitrate.map(Int64.init), audioBitrate: stats.audioBitrate.map(Int64.init),
      bufferedBytes: stats.bufferedBytes, renderedFrames: stats.renderedFrames.map(Int64.init))
  }
}

extension CapabilitiesMessage {
  init(_ can: SkyCapabilities) {
    self.init(
      name: can.name, hls: can.hls, dash: can.dash, dashLive: can.dashLive, dashMultiPeriod: can.dashMultiPeriod,
      clearKey: can.clearKey, clearKeyMultiKey: can.clearKeyMultiKey, widevine: can.widevine,
      headers: HeaderSupportMessage(can.headers), videoInterceptor: can.videoInterceptor,
      dnsOverHttps: can.dnsOverHttps, serverCookies: can.serverCookies,
      authorizationStays: can.authorizationStays, byteBudget: can.byteBudget, backBuffer: can.backBuffer,
      diskCache: can.diskCache, adaptiveBitrate: can.adaptiveBitrate,
      videoSelection: VideoSelectionMessage(can.videoSelection), preload: can.preload,
      keepsPicture: can.keepsPicture, seekPreviews: can.seekPreviews,
      scrubbing: can.scrubbing, frameStep: can.frameStep, liveEdgeSeek: can.liveEdgeSeek, dvrWindow: can.dvrWindow,
      minRate: can.minRate, maxRate: can.maxRate, maxVolume: can.maxVolume, audioDelay: can.audioDelay,
      audioDelayMostMs: can.audioDelayMostMs, audioPassthrough: can.audioPassthrough,
      audioCompressor: can.audioCompressor,
      decoderModes: can.decoderModes.map { DecoderModeMessage($0) }, tunneling: can.tunneling,
      frameRateMatching: can.frameRateMatching, toneMapping: can.toneMapping, deinterlace: can.deinterlace,
      hdrOutput: can.hdrOutput, videoFits: can.videoFits.map { VideoFitMessage($0) },
      videoTransform: can.videoTransform, rendersTextSubtitles: can.rendersTextSubtitles,
      externalSubtitles: can.externalSubtitles, externalSubtitlesWithoutReload: can.externalSubtitlesWithoutReload,
      // Dart draws the text and styles it, so no engine here has a field to name.
      subtitleStyleFields: [], assStyleOverride: can.assStyleOverride, subtitleDelay: can.subtitleDelay,
      embeddedSubtitleDelay: can.embeddedSubtitleDelay, subtitleEncoding: can.subtitleEncoding,
      secondarySubtitles: can.secondarySubtitles, pip: can.pip, backgroundAudio: can.backgroundAudio,
      mediaSession: can.mediaSession, stats: can.stats)
  }
}

extension HeaderSupportMessage {
  init(_ headers: SkyHeaderSupport) {
    self =
      switch headers {
      case .none: .none
      case .userAgentAndReferer: .userAgentAndReferer
      case .userAgentAndCookie: .userAgentAndCookie
      case .all: .all
      }
  }
}

extension VideoSelectionMessage {
  init(_ selection: SkyVideoSelection) {
    self =
      switch selection {
      case .none: .none
      case .pin: .pin
      case .cap: .cap
      }
  }
}

extension DecoderModeMessage {
  init(_ mode: SkyDecoderMode) {
    self =
      switch mode {
      case .auto: .auto
      case .hwPlusSw: .hwPlusSw
      case .swPlusHw: .swPlusHw
      case .hwOnly: .hwOnly
      case .hwPreferSwAudio: .hwPreferSwAudio
      case .hwPreferHwAudio: .hwPreferHwAudio
      }
  }
}

extension VideoFitMessage {
  init(_ fit: SkyVideoFit) {
    self =
      switch fit {
      case .fit: .fit
      case .crop: .crop
      case .stretch: .stretch
      case .original: .original
      }
  }
}
