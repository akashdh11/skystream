import Foundation

/// What an engine's error is called in the contract. The words are ours: an engine's own can hold an address or a key,
/// so nothing here takes one in, not even to shorten it.
public enum FailureMapper {
  /// What a failure's kind doesn't say, and whoever handles it has to know.
  public enum Cause: Sendable, Equatable {
    /// No connection, a broken one, a time-out, or a server in trouble: another try may help.
    case connection
    /// The server has answered, and said no.
    case refused
    /// It will be the same the next time.
    case lasting
    /// mpv plays on where AetherEngine can't: without room for its files, and with a server that makes up what it sends
    /// from the middle of a file. TV archives do that, and mpv finds its way in a transport stream. AetherEngine could
    /// only read such a source from its start (`sequentialOrigin`), and never seek.
    case onlyAether
    /// mpv doesn't know the format. AetherEngine may.
    case unknownFormat
    /// There is no film in it, whoever looks.
    case noFilm
  }

  public struct Finding: Sendable, Equatable {
    public var failure: SkyFailure
    public var cause: Cause
    /// The server's own wish, in seconds, where its answer has come to us.
    public var retryAfter: Double?

    public init(failure: SkyFailure, cause: Cause) {
      self.failure = failure
      self.cause = cause
    }

    fileprivate init(_ kind: SkyFailureKind, _ message: String, _ cause: Cause) {
      self.init(failure: SkyFailure(kind: kind, message: message), cause: cause)
    }

    /// The link has run out, or the server lets nobody in for a while: only time and a new link can tell.
    public var isForbidden: Bool { cause == .refused && failure.httpStatus == 403 }

    /// The film was there, and by now the server hasn't got it: for the app that is a link that has run out.
    public var asLinkGone: Finding {
      var finding = self
      finding.failure.kind = .expired
      return finding
    }

    /// The same from an engine that goes on trying by itself.
    public var whileTheEngineTries: Finding {
      var finding = self
      finding.failure.recoverable = true
      return finding
    }
  }

  // MARK: a server's answer

  /// 403 and 410 mean everywhere that a link has run out: the app asks its extension for a new one.
  public static func http(_ status: Int) -> Finding {
    let cause: Cause = [408, 425, 429].contains(status) || status >= 500 ? .connection : .refused
    let kind: SkyFailureKind = status == 403 || status == 410 ? .expired : .network
    return Finding(failure: SkyFailure(kind: kind, message: "HTTP \(status)", httpStatus: status), cause: cause)
  }

  private static func isRefusal(_ code: Int) -> Bool { (400...599).contains(code) }

  /// So many a site says it, with status 200. See `WebPage`.
  public static let pageInstead = Finding(.expired, "A web page came in the film's place", .refused)

  // MARK: AetherEngine

  /// The version whose `PlaybackErrorInfo.swift` this table was made from. A test holds it against `Package.swift`.
  static let aetherVersion = "7.85.0"

  static let aetherKinds: [String: (kind: SkyFailureKind, cause: Cause)] = [
    "sourceOpenFailed": (.source, .lasting),
    "sourceRefused": (.network, .refused),
    // Nothing is wrong with the film, but no other try changes a certificate.
    "sourceCertificateRejected": (.network, .lasting),
    "sourceFabricatesRanges": (.source, .onlyAether),
    "customSourceProbeFailed": (.source, .lasting),
    "hlsFormatUnsupported": (.unsupported, .lasting),
    "hlsIngestFailed": (.source, .lasting),
    "liveSourceUnavailable": (.network, .connection),
    "hlsPlaylistOnRawLivePath": (.source, .lasting),
    "dolbyVisionRequiresHardware": (.decoder, .lasting),
    "demuxedAudioLiveUnsupported": (.unsupported, .lasting),
    "encryptedWithoutKey": (.drm, .lasting),
    "decryptionFailed": (.drm, .lasting),
    "nativeItemFailed": (.unknown, .lasting),
    "noPlayableTrackWithinBudget": (.source, .lasting),
    "masterPlaylistRejected": (.source, .lasting),
    "vodSourceFailed": (.network, .connection),
    "sourceRateLimited": (.network, .connection),
    "softwarePipelineFailed": (.decoder, .lasting),
    "audioSessionFailed": (.unknown, .lasting),
    "reloadFailed": (.network, .connection),
    "liveReloadNeverReady": (.network, .connection),
    "audioTrackSwitchFailed": (.decoder, .lasting),
    "audioBridgeProducedNoOutput": (.decoder, .lasting),
    "storageExhausted": (.unknown, .onlyAether),
  ]

  /// So the engine calls it as well when its reader has lost the source: the open, the item or the decoder has failed.
  private static let mayBeTheConnection: Set = [
    "sourceOpenFailed", "customSourceProbeFailed", "nativeItemFailed", "softwarePipelineFailed", "audioSessionFailed",
    "audioTrackSwitchFailed",
  ]

  /// From `PlaybackErrorInfo`: `kind`, `underlyingDomain`, `underlyingCode` and `ffmpegErrorCode`. `container`: FFmpeg's
  /// name for the file's format. `sourceIsAway`: right before it the engine's phase was `stalled`. The software and the
  /// sound route say nothing else about it.
  ///
  /// A kind that is new to us is `unknown`, unless what lies under it says more.
  public static func aether(
    kind: String, domain: String? = nil, code: Int? = nil, ffmpeg: Int? = nil, container: String? = nil,
    sourceIsAway: Bool = false
  ) -> Finding {
    if let code, isRefusal(code), kind == "sourceRefused" || kind == "sourceRateLimited" { return http(code) }
    // "Server incorrectly configured": it sends no parts, and AVPlayer plays a sound file only in parts. mpv takes it whole.
    if kind == "audioSessionFailed", domain == "AVFoundationErrorDomain", code == -11850 {
      return Finding(.source, "AVFoundationErrorDomain -11850", .onlyAether)
    }
    // The engine has judged the certificate, and some of its codes stand for a broken handshake as well.
    if kind != "sourceCertificateRejected", let domain, let code, let finding = known(domain, code) { return finding }

    let row = aetherKinds[kind]
    var message = row == nil ? "AetherEngine, an error of a new kind" : "AetherEngine \(kind)"
    if let ffmpeg {
      message += ", FFmpeg \(ffmpeg)"
    } else if let code {
      message += domain.flatMap { ownWords[$0] }.map { ", \($0) \(code)" } ?? " \(code)"
    }
    // The reader gives a connection up with one of these two. While a file opens, FFmpeg often makes "invalid data" of
    // it: nobody can tell that from a broken file, and `RecoveryPolicy` goes by what was before.
    // The film had been open, and doesn't open again: `openFailed`, the first of that error's cases.
    let isLost = kind == "audioTrackSwitchFailed" && domain == opener && code == 0
    if isLost || mayBeTheConnection.contains(kind) && (sourceIsAway || ffmpeg == -1 || ffmpeg == -5) {
      return Finding(.network, message, .connection)
    }
    // mpv finds its way in a stream or an MKV whose bytes lie elsewhere. An MP4 is lost there, and may look like its end:
    // `FallbackBudget` would still send a bad `source` to it, and it is the server that is at fault.
    if kind == "sourceFabricatesRanges", container?.contains("mp4") == true {
      return Finding(.network, message, .lasting)
    }
    // Its muxer has given up, and the source is fine. mpv repackages nothing.
    if kind == "vodSourceFailed", code == -22 { return Finding(.decoder, message, .lasting) }
    let isMedia = kind == "nativeItemFailed" && domain == coreMedia
    return Finding(isMedia ? .decoder : row?.kind ?? .unknown, message, row?.cause ?? .lasting)
  }

  /// Its certificate, or the handshake before that: the engine has one name for both.
  static func isAboutTheHandshake(_ finding: Finding) -> Bool {
    finding.failure.message.hasPrefix("AetherEngine sourceCertificateRejected")
  }

  /// The sound has no way out on this route: AetherEngine's `audioDelivery` is `droppedNoPipeline`.
  public static let droppedSound = Finding(.decoder, "The sound can't be decoded on this route", .lasting)

  /// See `MpvBreak`.
  public static let unplayedEnd = Finding(.source, "It was at its end at once", .lasting)

  /// Its server sends the film only from its start, whatever part it is asked for. Said where a load should have begun
  /// further in: the same link plays from its beginning, and only the app knows whether anybody wants that.
  public static let wholeFileOnly = Finding(.wholeFileOnly, "The server sends the film only from its start", .lasting)

  /// The same from a server that has sent parts of this very film before. One that is only half awake says so too, and
  /// it may come round.
  static let wholeFileOnlyForNow = Finding(failure: wholeFileOnly.failure, cause: .connection)

  /// See `RouteVerdict`.
  public static let notForAVPlayer = Finding(.decoder, "AVPlayer can't show this picture", .lasting)

  /// The file doesn't say how long it is, and AetherEngine could only play it as a channel. mpv finds its end.
  public static let noLength = Finding(.decoder, "The file has no length", .lasting)
  /// The same, but only the app has said that it is a film. Some extensions hand over a channel as one.
  public static let saysNoLength = Finding(.decoder, "The stream says no length", .lasting)

  /// See `AskingLoop`. mpv takes the end of such a file for what it is.
  public static let endlessAsking = Finding(.source, "The file is shorter than its server says", .onlyAether)

  /// A pack of files, for one. FFmpeg takes some of its bytes for the beginning of a sound, and what comes out is noise.
  public static let noFilm = Finding(.source, "There is no film in the file", .noFilm)

  // MARK: the system

  private static let coreMedia = "CoreMediaErrorDomain"
  private static let hlsReader = "AetherEngine.HLSIngestError"
  private static let fileReader = "AetherEngine.AVIOReaderError"
  private static let opener = "AetherEngine.HLSVideoEngine.HLSVideoEngineError"

  /// Only these domains stand in a message. Any other is whatever somebody put there.
  private static let ownWords = [
    NSURLErrorDomain: NSURLErrorDomain, coreMedia: coreMedia, hlsReader: "HLSIngestError",
    fileReader: "AVIOReaderError",
    "AVFoundationErrorDomain": "AVFoundationErrorDomain", NSOSStatusErrorDomain: NSOSStatusErrorDomain,
    NSPOSIXErrorDomain: NSPOSIXErrorDomain, NSCocoaErrorDomain: NSCocoaErrorDomain,
  ]

  /// The errors that speak for themselves, whoever hands them on.
  private static func known(_ domain: String, _ code: Int) -> Finding? {
    let message = "\(ownWords[domain] ?? "") \(code)"
    switch (domain, code) {
    case (NSURLErrorDomain, _): return url(code)
    // AVPlayer's own numbers for a refusal, for a segment that didn't come, a playlist that stands still or doesn't come
    // (-16839), and a server in trouble: a 500 and a 503. The last is for a channel that has stopped.
    case (coreMedia, -16840): return http(401)
    case (coreMedia, -12660): return http(403)
    case (coreMedia, -12938): return http(404)
    case (coreMedia, -12668): return http(410)
    case (coreMedia, -12889), (coreMedia, -12888), (coreMedia, -16839), (coreMedia, -16847), (coreMedia, -16849),
      ("AVFoundationErrorDomain", -11866):
      return Finding(.network, message, .connection)
    // It "can no longer be played". The film may be fine, so it gets another try; see `question`.
    case ("AVFoundationErrorDomain", -11867): return Finding(.network, noLongerPlayable, .connection)
    // It has no decoder, or the one it has gave up; it can't read what it gets. mpv may.
    case ("AVFoundationErrorDomain", -11833), ("AVFoundationErrorDomain", -11821):
      return Finding(.decoder, message, .lasting)
    case ("AVFoundationErrorDomain", -11828), ("AVFoundationErrorDomain", -11829):
      return Finding(.source, message, .lasting)
    // `playlistUnreachable` and `ingestStalled`; a playlist or key that is broken; what the reader can't do.
    case (hlsReader, 0), (hlsReader, 5): return Finding(.network, message, .connection)
    case (hlsReader, 1), (hlsReader, 2): return Finding(.source, message, .lasting)
    case (hlsReader, 3), (hlsReader, 4), (hlsReader, 6): return Finding(.unsupported, message, .lasting)
    // `noResponse` and `requestTimeout`. Swift counts the cases that carry a value first.
    case (fileReader, 3), (fileReader, 4): return Finding(.network, message, .connection)
    default: return nil
    }
  }

  /// A code of `NSURLErrorDomain`.
  public static func url(_ code: Int) -> Finding {
    let message = "\(NSURLErrorDomain) \(code)"
    switch code {
    // So the system calls a 401, a 403 and a 404 or 410 where it doesn't hand on the answer itself.
    case NSURLErrorUserAuthenticationRequired: return http(401)
    case NSURLErrorNoPermissionsToReadFile: return http(403)
    case NSURLErrorFileDoesNotExist: return Finding(.network, message, .refused)
    case NSURLErrorBadURL, NSURLErrorUnsupportedURL, NSURLErrorHTTPTooManyRedirects,
      NSURLErrorAppTransportSecurityRequiresSecureConnection,
      NSURLErrorClientCertificateRequired...NSURLErrorServerCertificateHasBadDate:
      return Finding(.network, message, .lasting)
    default: return Finding(.network, message, .connection)
    }
  }

  /// What a load or a request of ours throws. Nil: it was cancelled, and that is no failure.
  public static func thrown(_ error: any Error) -> Finding? {
    if error is CancellationError { return nil }
    let all = chain(error as NSError)
    if all.contains(where: { $0.domain == NSURLErrorDomain && $0.code == NSURLErrorCancelled }) { return nil }
    return known(all) ?? Finding(.source, "The source couldn't be opened", .lasting)
  }

  /// Why AVPlayer has given its item up: the item's `error`, or the one in its last notification. Nil: it doesn't say.
  public static func item(_ error: NSError?) -> Finding {
    guard let error else { return lostConnection }
    return known(chain(error)) ?? aether(kind: "nativeItemFailed", domain: error.domain, code: error.code)
  }

  /// An error and all that lies beneath it.
  private static func chain(_ error: NSError) -> [NSError] {
    var all = [error]
    while all.count < 6, let next = all.last?.userInfo[NSUnderlyingErrorKey] as? NSError { all.append(next) }
    return all
  }

  /// AVPlayer calls a 410 and a 500 the same, and only beneath that stands what the server has answered.
  private static func known(_ chain: [NSError]) -> Finding? {
    let all = chain.compactMap { known($0.domain, $0.code) }
    return all.first { $0.failure.httpStatus != nil } ?? all.first
  }

  private static let noLongerPlayable = "AVFoundationErrorDomain -11867"

  /// A film that AVPlayer reads from its server by itself has ended. How many seconds the server may take to say what it
  /// refuses, before that counts: it may be the text alone, and the film goes on without it. Nil: it isn't asked.
  ///
  /// `hasText`: AVPlayer has had one to show, and `isTextOn`: it still has.
  public static func question(about finding: Finding, hasText: Bool, isTextOn: Bool) -> Double? {
    // AVPlayer says it of two things: every quality names a text that isn't there, or a text was switched off while its
    // parts were missing. The film gets another try anyway, so nobody waits for long, and for the second not at all.
    if finding.failure.message == noLongerPlayable { return isTextOn ? 4 : nil }
    return finding.failure.kind == .unknown || finding.cause == .refused && hasText ? 8 : nil
  }

  /// A line of the item's `errorLog()`: `errorStatusCode` and `errorComment`. It is the only place where AVPlayer tells
  /// what a server answered. Nil: it tells nothing of that kind.
  public static func errorLog(code: Int, comment: String?) -> Finding? {
    if isRefusal(code) { return http(code) }
    if let words = comment, let start = words.range(of: "HTTP ")?.upperBound {
      let digits = words[start...].prefix { $0.isNumber }
      if digits.count == 3, let status = Int(digits), isRefusal(status) { return http(status) }
    }
    return code == -12660 || code == -12938 ? known(coreMedia, code) : nil
  }

  // MARK: what nobody says

  /// Broken off, without a word from the server.
  public static let lostConnection = Finding(.network, "The connection was lost", .connection)

  /// Nothing came any more, and nobody said why.
  public static func silence(_ seconds: Int) -> Finding {
    Finding(.network, "Nothing came for \(seconds) s", .connection)
  }

  // MARK: mpv

  /// A `MPV_ERROR_…` at the end of a file. `before`: what `MpvBreak` found in the lines ahead of it, for mpv calls a
  /// refused stream an unknown format.
  public static func mpv(
    _ error: Int, before: Finding? = nil, isLocal: Bool = false, hasKeys: Bool = false, missesDecoder: Bool = false
  ) -> Finding {
    let message = "mpv \(error)"
    switch error {
    case -13:
      return before ?? (isLocal ? Finding(.source, message, .lasting) : Finding(.network, message, .connection))
    case -17: return before ?? Finding(.source, message, .unknownFormat)
    case -16 where missesDecoder: return Finding(.decoder, message, .lasting)
    case -16: return before ?? Finding(hasKeys ? .drm : .source, message, .lasting)
    case -18: return Finding(.unsupported, message, .lasting)
    default: return Finding(.unknown, message, .lasting)
    }
  }

  /// mpv plays on and shows nothing.
  public static let wrongKey = Finding(.drm, "A key is missing or doesn't fit", .lasting)
}
