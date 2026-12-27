#if DEBUG
  import Foundation
  import SkyPlayerCore

  /// Shows what `MessageConverters` do, for example/integration_test/bridge_test.dart. A converter that mixes up two
  /// fields shows nowhere else.
  @MainActor
  enum MessageExamples {
    /// The values of one message. Each is another one than those before it, and the test counts in the same way.
    ///
    /// Two flags can't differ from a third. So every message is sent in several rounds, over which no two flags are
    /// alike, and each enum goes through all its cases. In the last round everything that may be missing is.
    private struct Values {
      static let rounds = 9
      let round: Int
      private var numbers = 0
      private var flags = 0

      init(round: Int) { self.round = round }

      mutating func number() -> Int {
        numbers += 1
        return 1000 * (round + 1) + numbers
      }
      mutating func long() -> Int64 { Int64(number()) }
      mutating func real() -> Double { Double(number()) + 0.5 }
      mutating func text() -> String { "text \(number())" }
      mutating func flag() -> Bool {
        flags += 1
        return flags >> round & 1 == 1
      }
      func one<T>(of cases: [T]) -> T { cases[round % cases.count] }
      func maybe<T>(_ value: T) -> T? { round == Self.rounds - 1 ? nil : value }
    }

    /// Sends a snapshot and every kind of event in each round. The answer: the fields of a `StatsMessage` for each,
    /// since a player says those only when it is asked.
    static func send(to outbox: any PlayerOutbox, for player: Int64) -> [[Any?]] {
      (0..<Values.rounds).map { round in
        let openId = Int64(round + 1)
        outbox.show(snapshot(round), openId: openId, seekId: openId + 100, of: player)
        for event in events(round) { outbox.tell(event, openId: openId, of: player) }
        return StatsMessage(stats(round)).toList()
      }
    }

    private static func snapshot(_ round: Int) -> SkySnapshot {
      var any = Values(round: round)
      return SkySnapshot(
        state: any.one(of: SkyPlaybackState.allCases), paused: any.flag(), positionMs: any.long(),
        playing: any.flag(), rate: any.real(), durationMs: any.long(), bufferedMs: any.long(), isSeekable: any.flag(),
        isLive: any.flag(), atLiveEdge: any.flag(), volume: any.real(),
        route: any.maybe(any.one(of: SkyRoute.allCases)), seekableStartMs: any.maybe(any.long()),
        seekableEndMs: any.maybe(any.long()), liveOffsetMs: any.maybe(any.long()),
        videoWidth: any.maybe(any.number()), videoHeight: any.maybe(any.number()),
        bufferedFromMs: any.maybe(any.long()))
    }

    private static func events(_ round: Int) -> [SkyEvent] {
      var any = Values(round: round)
      let failure = SkyFailure(
        kind: any.one(of: SkyFailureKind.allCases), message: any.text(), httpStatus: any.maybe(any.number()),
        recoverable: any.flag())
      let tracks = [track(&any), track(&any)]
      let size = SkyEvent.videoSize(width: any.number(), height: any.number())
      let cues = SkyEvent.cues([cue(&any), cue(&any)], second: any.maybe([cue(&any)]))
      let decoder = SkyEvent.decoder(
        name: any.text(), type: any.one(of: SkyTrackType.allCases), isHardware: any.flag())
      let pip = SkyEvent.pip(any.flag())
      let command = SkyRemoteCommand(
        any.one(of: SkyRemoteAction.allCases), positionMs: any.maybe(any.long()), handled: any.flag())
      return [
        .failed(failure), .tracks(tracks), size, cues, decoder, pip, .remote(command),
        .capabilities(capabilities(round)),
      ]
    }

    private static func track(_ any: inout Values) -> SkyTrack {
      SkyTrack(
        type: any.one(of: SkyTrackType.allCases), id: any.text(), label: any.text(), language: any.maybe(any.text()),
        codec: any.maybe(any.text()), width: any.maybe(any.number()), height: any.maybe(any.number()),
        frameRate: any.maybe(any.real()), bitrate: any.maybe(any.number()), channels: any.maybe(any.number()),
        hdr: any.maybe(any.text()), isDefault: any.flag(), forced: any.flag(), commentary: any.flag(),
        hearingImpaired: any.flag(), external: any.flag(), selected: any.flag())
    }

    private static func cue(_ any: inout Values) -> SkyCue {
      let spans = [span(&any), span(&any)]
      return SkyCue(
        id: any.number(), start: any.real(), end: any.real(), spans: spans,
        placement: any.one(of: [.bottom, .middle, .top]))
    }

    private static func span(_ any: inout Values) -> SkyCueSpan {
      // An opaque colour is above what a signed number of 32 bits holds.
      let text = any.text()
      let argb = any.maybe(0xFF00_0000 + UInt32(any.number()))
      return SkyCueSpan(text, bold: any.flag(), italic: any.flag(), underline: any.flag(), textArgb: argb)
    }

    private static func stats(_ round: Int) -> SkyStats {
      var any = Values(round: round)
      return SkyStats(
        route: any.maybe(any.one(of: SkyRoute.allCases)), droppedFrames: any.number(),
        renderedFrames: any.maybe(any.number()), videoDecoder: any.maybe(any.text()),
        audioDecoder: any.maybe(any.text()), hardwareVideo: any.maybe(any.flag()),
        videoBitrate: any.maybe(any.number()), audioBitrate: any.maybe(any.number()),
        bufferedBytes: any.maybe(any.long()), extra: [any.text(): any.text()])
    }

    /// In the order of the fields, as the test goes through them.
    private static func capabilities(_ round: Int) -> SkyCapabilities {
      var any = Values(round: round)
      var can = SkyCapabilities(name: any.text())
      for flag in [
        \SkyCapabilities.hls, \.dash, \.dashLive, \.dashMultiPeriod, \.clearKey, \.clearKeyMultiKey, \.widevine,
      ] {
        can[keyPath: flag] = any.flag()
      }
      can.headers = any.one(of: SkyHeaderSupport.allCases)
      for flag in [
        \SkyCapabilities.videoInterceptor, \.dnsOverHttps, \.serverCookies, \.authorizationStays, \.byteBudget,
        \.backBuffer, \.diskCache, \.adaptiveBitrate,
      ] {
        can[keyPath: flag] = any.flag()
      }
      can.videoSelection = any.one(of: SkyVideoSelection.allCases)
      for flag in [
        \SkyCapabilities.preload, \.keepsPicture, \.seekPreviews, \.scrubbing, \.frameStep, \.liveEdgeSeek, \.dvrWindow,
      ] {
        can[keyPath: flag] = any.flag()
      }
      can.minRate = any.real()
      can.maxRate = any.real()
      can.maxVolume = any.real()
      can.audioDelay = any.flag()
      can.audioDelayMostMs = any.maybe(any.long())
      for flag in [\SkyCapabilities.audioPassthrough, \.audioCompressor] {
        can[keyPath: flag] = any.flag()
      }
      can.decoderModes = [any.one(of: SkyDecoderMode.allCases)]
      for flag in [
        \SkyCapabilities.tunneling, \.frameRateMatching, \.toneMapping, \.deinterlace, \.hdrOutput,
      ] {
        can[keyPath: flag] = any.flag()
      }
      can.videoFits = [any.one(of: SkyVideoFit.allCases)]
      for flag in [
        \SkyCapabilities.videoTransform, \.rendersTextSubtitles, \.externalSubtitles, \.externalSubtitlesWithoutReload,
        \.assStyleOverride, \.subtitleDelay, \.embeddedSubtitleDelay, \.subtitleEncoding, \.secondarySubtitles, \.pip,
        \.backgroundAudio, \.mediaSession, \.stats,
      ] {
        can[keyPath: flag] = any.flag()
      }
      return can
    }

    // MARK: - What Dart sends

    /// What a message has become, field by field: maps, lists, and the names of enum cases. Nil where the converter
    /// gives none.
    static func read(_ data: Data) -> Any? {
      switch MessagesPigeonCodec.shared.decode(data) {
      case let it as OpenRequest: SkyOpenRequest(it).flatMap(plain)
      case let it as SubtitleMessage: SkySubtitle(it).flatMap(plain)
      case let it as OptionsMessage: plain(SkyOptions(it))
      case let it as SubtitleStyleMessage: plain(SkyAssRendering(it.assRendering))
      case let it as TrackTypeMessage: plain(SkyTrackType(it))
      case let it as VideoFitMessage: plain(SkyVideoFit(it))
      default: nil
      }
    }

    private static func plain(_ value: Any) -> Any? {
      switch value {
      // These three hide what they hold.
      case let it as SkySource:
        return [
          "kind": plain(it.kind), "url": plain(it.url), "mediaType": plain(it.mediaType), "headers": it.headers,
          "clearKeys": it.clearKeys, "drm": plain(it.drm), "subtitles": plain(it.subtitles),
          "isLiveHint": it.isLiveHint, "isKnownFilm": it.isKnownFilm,
        ]
      case let it as SkySubtitle:
        return [
          "url": plain(it.url), "headers": it.headers, "language": it.language, "label": it.label,
          "charset": it.charset, "mimeType": it.mimeType,
        ]
      case let it as SkyMetadata:
        return [
          "title": it.title, "subtitle": it.subtitle as Any, "artworkUrl": it.artworkUrl.flatMap(plain) as Any,
          "durationMs": it.durationMs as Any, "hasNext": it.hasNext, "hasPrevious": it.hasPrevious,
          "canSeek": it.canSeek,
        ]
      case let it as URL:
        return it.absoluteString
      case is String, is Bool, is Int, is Int64, is Double:
        return value
      default:
        break
      }
      let mirror = Mirror(reflecting: value)
      switch mirror.displayStyle {
      case .optional: return mirror.children.first.flatMap { plain($0.value) }
      case .enum: return "\(value)"
      case .collection: return mirror.children.map { plain($0.value) }
      default: return Dictionary(uniqueKeysWithValues: mirror.children.map { ($0.label ?? "", plain($0.value)) })
      }
    }
  }
#endif
