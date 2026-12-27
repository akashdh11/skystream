import Foundation
import XCTest

@testable import SkyPlayerCore

final class FailureMapperTests: XCTestCase {
  private typealias Cause = FailureMapper.Cause

  // MARK: AetherEngine

  /// `PlaybackErrorKind` of AetherEngine 7.85.0, member by member.
  private let kinds: [(String, SkyFailureKind, Cause)] = [
    ("sourceOpenFailed", .source, .lasting),
    ("sourceRefused", .network, .refused),
    ("sourceCertificateRejected", .network, .lasting),
    ("sourceFabricatesRanges", .source, .onlyAether),
    ("customSourceProbeFailed", .source, .lasting),
    ("hlsFormatUnsupported", .unsupported, .lasting),
    ("hlsIngestFailed", .source, .lasting),
    ("liveSourceUnavailable", .network, .connection),
    ("hlsPlaylistOnRawLivePath", .source, .lasting),
    ("dolbyVisionRequiresHardware", .decoder, .lasting),
    ("demuxedAudioLiveUnsupported", .unsupported, .lasting),
    ("encryptedWithoutKey", .drm, .lasting),
    ("decryptionFailed", .drm, .lasting),
    ("nativeItemFailed", .unknown, .lasting),
    ("noPlayableTrackWithinBudget", .source, .lasting),
    ("masterPlaylistRejected", .source, .lasting),
    ("vodSourceFailed", .network, .connection),
    ("sourceRateLimited", .network, .connection),
    ("softwarePipelineFailed", .decoder, .lasting),
    ("audioSessionFailed", .unknown, .lasting),
    ("reloadFailed", .network, .connection),
    ("liveReloadNeverReady", .network, .connection),
    ("audioTrackSwitchFailed", .decoder, .lasting),
    ("audioBridgeProducedNoOutput", .decoder, .lasting),
    ("storageExhausted", .unknown, .onlyAether),
  ]

  func testEveryKindOfAetherEngineHasItsRow() {
    for (name, kind, cause) in kinds {
      let finding = FailureMapper.aether(kind: name)
      XCTAssertEqual(finding.failure.kind, kind, name)
      XCTAssertEqual(finding.cause, cause, name)
      XCTAssertFalse(finding.failure.recoverable, name)
    }
    XCTAssertEqual(kinds.count, 25)
    XCTAssertEqual(Set(kinds.map(\.0)), Set(FailureMapper.aetherKinds.keys), "the table and this list differ")
  }

  /// The engine's kinds can't be counted from here, so a new version has to be looked at by a person.
  func testTheKindsWereReadInTheVersionWeBuildWith() throws {
    let package = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
      .deletingLastPathComponent().appendingPathComponent("Package.swift")
    let pinned = try String(contentsOf: package, encoding: .utf8).split(separator: "\n")
      .first { $0.contains("/AetherEngine\"") }
    let version = try XCTUnwrap(pinned?.split(separator: "\"").dropLast().last)
    XCTAssertEqual(
      String(version), FailureMapper.aetherVersion,
      "compare the new PlaybackErrorInfo.swift with FailureMapper.aetherKinds, then set the version there")
  }

  func testAKindWeDoNotKnowIsUnknownAndItsNameIsNotRepeated() {
    let finding = FailureMapper.aether(kind: "somethingNew https://film.example/?token=private", code: 7)
    XCTAssertEqual(finding.failure.kind, .unknown)
    XCTAssertEqual(finding.cause, .lasting)
    XCTAssertFalse(finding.failure.message.contains("somethingNew"))
    XCTAssertFalse(finding.failure.message.contains("private"))
  }

  func testAStatusDecidesWhateverTheEngineCallsIt() {
    let rows: [(Int, SkyFailureKind, Cause)] = [
      (400, .network, .refused), (401, .network, .refused), (403, .expired, .refused), (404, .network, .refused),
      (408, .network, .connection), (410, .expired, .refused), (416, .network, .refused),
      (425, .network, .connection), (429, .network, .connection), (451, .network, .refused),
      (500, .network, .connection),
      (503, .network, .connection), (509, .network, .connection),
    ]
    for (status, kind, cause) in rows {
      let expected = FailureMapper.Finding(
        failure: SkyFailure(kind: kind, message: "HTTP \(status)", httpStatus: status), cause: cause)
      XCTAssertEqual(FailureMapper.http(status), expected)
      for name in ["sourceRefused", "sourceRateLimited"] {
        XCTAssertEqual(FailureMapper.aether(kind: name, code: status), expected, "\(name) \(status)")
      }
    }
  }

  /// A reader's own number is no status, whatever it looks like.
  func testOnlyTheTwoKindsThatCarryAStatusAreReadAsOne() {
    let finding = FailureMapper.aether(kind: "vodSourceFailed", code: 403)
    XCTAssertEqual(finding.failure.kind, .network)
    XCTAssertNil(finding.failure.httpStatus)
    XCTAssertEqual(finding.failure.message, "AetherEngine vodSourceFailed 403")
  }

  func testAnUnderlyingErrorOfTheURLSystemDecides() {
    let rows: [(Int, SkyFailureKind, Int?, Cause)] = [
      (NSURLErrorNotConnectedToInternet, .network, nil, .connection),
      (NSURLErrorTimedOut, .network, nil, .connection),
      (NSURLErrorCannotFindHost, .network, nil, .connection),
      (NSURLErrorCannotConnectToHost, .network, nil, .connection),
      (NSURLErrorNetworkConnectionLost, .network, nil, .connection),
      (NSURLErrorDNSLookupFailed, .network, nil, .connection),
      (NSURLErrorSecureConnectionFailed, .network, nil, .connection),
      (NSURLErrorNoPermissionsToReadFile, .expired, 403, .refused),
      (NSURLErrorUserAuthenticationRequired, .network, 401, .refused),
      (NSURLErrorFileDoesNotExist, .network, nil, .refused),
      (NSURLErrorBadURL, .network, nil, .lasting),
      (NSURLErrorUnsupportedURL, .network, nil, .lasting),
      (NSURLErrorHTTPTooManyRedirects, .network, nil, .lasting),
      (NSURLErrorAppTransportSecurityRequiresSecureConnection, .network, nil, .lasting),
      (NSURLErrorServerCertificateHasBadDate, .network, nil, .lasting),
      (NSURLErrorServerCertificateUntrusted, .network, nil, .lasting),
      (NSURLErrorClientCertificateRequired, .network, nil, .lasting),
    ]
    for (code, kind, status, cause) in rows {
      for name in ["sourceOpenFailed", "nativeItemFailed", "liveSourceUnavailable", "reloadFailed", "somethingNew"] {
        let finding = FailureMapper.aether(kind: name, domain: NSURLErrorDomain, code: code)
        XCTAssertEqual(finding.failure.kind, kind, "\(name) \(code)")
        XCTAssertEqual(finding.failure.httpStatus, status, "\(name) \(code)")
        XCTAssertEqual(finding.cause, cause, "\(name) \(code)")
        let message = status.map { "HTTP \($0)" } ?? "NSURLErrorDomain \(code)"
        XCTAssertEqual(finding.failure.message, message)
      }
    }
  }

  /// Its reader gives up a connection with one of two codes, and shows a phase of its own while the source is away. The
  /// engine calls what comes of it a source that can't be opened, or a decoder that has failed.
  func testAReaderThatHasGivenUpIsALostConnection() {
    let names = [
      "sourceOpenFailed", "customSourceProbeFailed", "nativeItemFailed", "softwarePipelineFailed", "audioSessionFailed",
      "audioTrackSwitchFailed",
    ]
    for name in names {
      let lost = [
        FailureMapper.aether(kind: name, domain: "AetherEngine.DemuxerError", code: 0, ffmpeg: -5),
        FailureMapper.aether(kind: name, ffmpeg: -1), FailureMapper.aether(kind: name, sourceIsAway: true),
        FailureMapper.aether(kind: name, domain: "CoreMediaErrorDomain", code: -12909, sourceIsAway: true),
      ]
      for finding in lost {
        XCTAssertEqual(finding.failure.kind, .network, name)
        XCTAssertEqual(finding.cause, .connection, name)
      }
      // "Invalid data": the file, or a connection that broke while it opened. `RecoveryPolicy` knows more.
      let broken = FailureMapper.aether(kind: name, ffmpeg: -1_094_995_529)
      XCTAssertEqual(broken.failure.kind, FailureMapper.aether(kind: name).failure.kind, name)
      XCTAssertEqual(broken.cause, .lasting, name)
      XCTAssertEqual(broken.failure.message, "AetherEngine \(name), FFmpeg -1094995529")
    }
    // These name their own reason.
    for name in ["encryptedWithoutKey", "storageExhausted", "hlsFormatUnsupported", "sourceCertificateRejected"] {
      XCTAssertEqual(
        FailureMapper.aether(kind: name, ffmpeg: -5, sourceIsAway: true).cause, FailureMapper.aetherKinds[name]?.cause)
    }
    XCTAssertEqual(FailureMapper.aether(kind: "sourceRefused", code: 404, sourceIsAway: true), FailureMapper.http(404))
  }

  /// mpv can seek in the one, and takes the other for a film that has ended. The engine catches the server at the first
  /// jump, so mostly before the first picture.
  func testMadeUpRangesOfAnMP4AreNothingForMpv() {
    let mp4 = "mov,mp4,m4a,3gp,3g2,mj2"
    let film = SkySource(kind: .remote, url: URL(string: "https://films.example/a.mp4")!, mediaType: .progressive)
    for (container, isForMpv) in [(nil, true), ("mpegts", true), ("matroska,webm", true), (mp4, false)] {
      let finding = FailureMapper.aether(kind: "sourceFabricatesRanges", container: container)
      XCTAssertEqual(finding.cause, isForMpv ? .onlyAether : .lasting)
      var budget = FallbackBudget()
      let next = budget.take(
        after: finding.failure, of: film, on: .aetherLoopback, hasBeenReady: false,
        onlyAetherMinds: finding.cause == .onlyAether)
      XCTAssertEqual(next, isForMpv ? RouteDecision.mpv(.fallback) : nil)
    }
    XCTAssertEqual(FailureMapper.aether(kind: "storageExhausted", container: mp4).cause, .onlyAether)
  }

  /// AVPlayer plays a sound file only from a server that sends parts of it, and no other try changes the server. mpv
  /// needs none. The engine waits for its source just then, and that is no lost connection either.
  func testASoundFileFromAServerThatKnowsNoPartsGoesToMpvAtOnce() {
    let song = SkySource(kind: .remote, url: URL(string: "https://films.example/a.wav")!, mediaType: .progressive)
    for sourceIsAway in [false, true] {
      let finding = FailureMapper.aether(
        kind: "audioSessionFailed", domain: "AVFoundationErrorDomain", code: -11850, sourceIsAway: sourceIsAway)
      XCTAssertEqual(finding.failure.kind, .source)
      XCTAssertEqual(finding.cause, .onlyAether)
      XCTAssertEqual(finding.failure.message, "AVFoundationErrorDomain -11850")
      var budget = FallbackBudget()
      let next = budget.take(
        after: finding.failure, of: song, on: .aetherAudio, hasBeenReady: false, onlyAetherMinds: true)
      XCTAssertEqual(next, .mpv(.fallback))
    }
    // A stream has other ways left before that one.
    let stream = FailureMapper.aether(kind: "nativeItemFailed", domain: "AVFoundationErrorDomain", code: -11850)
    XCTAssertEqual(stream.failure.kind, .unknown)
  }

  /// The source is there, and the engine can't put its sound into its own segments. mpv makes none.
  func testAFileThatCannotBeRepackagedIsNoLostConnection() {
    let finding = FailureMapper.aether(kind: "vodSourceFailed", code: -22)
    XCTAssertEqual(finding.failure.kind, .decoder)
    XCTAssertEqual(finding.cause, .lasting)
    XCTAssertEqual(FailureMapper.aether(kind: "vodSourceFailed", code: -5).cause, .connection)
  }

  /// The engine has settled it: no other try helps, though some of these codes also stand for a broken handshake.
  func testARefusedCertificateIsNotTriedAgain() {
    for code in NSURLErrorClientCertificateRequired...NSURLErrorSecureConnectionFailed {
      let finding = FailureMapper.aether(kind: "sourceCertificateRejected", domain: NSURLErrorDomain, code: code)
      XCTAssertEqual(finding.failure.kind, .network)
      XCTAssertEqual(finding.cause, .lasting, "\(code)")
    }
  }

  func testAPlayerItemThatFailedIsJudgedByItsDomain() {
    let rows: [(String?, Int?, SkyFailureKind, Int?, Cause)] = [
      ("CoreMediaErrorDomain", -12909, .decoder, nil, .lasting),
      ("CoreMediaErrorDomain", -12660, .expired, 403, .refused),
      ("CoreMediaErrorDomain", -12938, .network, 404, .refused),
      ("CoreMediaErrorDomain", -12889, .network, nil, .connection),
      ("CoreMediaErrorDomain", -12888, .network, nil, .connection),
      ("AVFoundationErrorDomain", -11833, .decoder, nil, .lasting),
      ("AVFoundationErrorDomain", -11821, .decoder, nil, .lasting),
      ("AVFoundationErrorDomain", -11828, .source, nil, .lasting),
      ("AVFoundationErrorDomain", -11829, .source, nil, .lasting),
      ("AVFoundationErrorDomain", -11867, .network, nil, .connection),
      ("AVFoundationErrorDomain", -11800, .unknown, nil, .lasting),
      (nil, nil, .unknown, nil, .lasting),
    ]
    for (domain, code, kind, status, cause) in rows {
      let finding = FailureMapper.aether(kind: "nativeItemFailed", domain: domain, code: code)
      XCTAssertEqual(finding.failure.kind, kind, "\(code ?? 0)")
      XCTAssertEqual(finding.failure.httpStatus, status, "\(code ?? 0)")
      XCTAssertEqual(finding.cause, cause, "\(code ?? 0)")
    }
  }

  /// The engine's own HLS reader says by a number what went wrong, and a stall is no broken playlist.
  func testTheHlsReadersOwnCodesDecide() {
    let rows: [(Int, SkyFailureKind, Cause)] = [
      (0, .network, .connection), (1, .source, .lasting), (2, .source, .lasting), (3, .unsupported, .lasting),
      (4, .unsupported, .lasting), (5, .network, .connection), (6, .unsupported, .lasting),
    ]
    for (code, kind, cause) in rows {
      for name in ["hlsIngestFailed", "hlsFormatUnsupported", "liveSourceUnavailable"] {
        let finding = FailureMapper.aether(kind: name, domain: "AetherEngine.HLSIngestError", code: code)
        XCTAssertEqual(finding.failure.kind, kind, "\(name) \(code)")
        XCTAssertEqual(finding.cause, cause, "\(name) \(code)")
      }
    }
  }

  /// So it says of a source that it opens anew, for another sound for one, while the server is away.
  func testAServerThatDoesntAnswerTheEnginesReaderIsALostConnection() {
    for name in ["sourceOpenFailed", "audioTrackSwitchFailed"] {
      for code in [3, 4] {
        let finding = FailureMapper.aether(kind: name, domain: "AetherEngine.AVIOReaderError", code: code)
        XCTAssertEqual(finding.failure.kind, .network, "\(name) \(code)")
        XCTAssertEqual(finding.cause, .connection, "\(name) \(code)")
        XCTAssertEqual(finding.failure.message, "AVIOReaderError \(code)")
      }
      let other = FailureMapper.aether(kind: name, domain: "AetherEngine.AVIOReaderError", code: 2)
      XCTAssertEqual(other.cause, .lasting, name)
    }
  }

  /// On AVPlayer's own route it wraps that up, and only a text says why. The film had been open, so it is no broken file.
  func testAFilmThatDoesntOpenAgainForAnotherSoundIsALostConnection() {
    let opener = "AetherEngine.HLSVideoEngine.HLSVideoEngineError"
    let lost = FailureMapper.aether(kind: "audioTrackSwitchFailed", domain: opener, code: 0)
    XCTAssertEqual(lost.failure.kind, .network)
    XCTAssertEqual(lost.cause, .connection)
    // `muxerInit`: the sound doesn't go into its files.
    XCTAssertEqual(FailureMapper.aether(kind: "audioTrackSwitchFailed", domain: opener, code: 3).cause, .lasting)
    XCTAssertEqual(FailureMapper.aether(kind: "sourceOpenFailed", domain: opener, code: 0).cause, .lasting)
  }

  func testAThrownErrorIsReadDownToTheURLErrorUnderIt() {
    let lost = NSError(domain: NSURLErrorDomain, code: NSURLErrorNetworkConnectionLost)
    let wrapped = NSError(domain: "Outer", code: 1, userInfo: [NSUnderlyingErrorKey: lost])
    let twice = NSError(domain: "Outermost", code: 1, userInfo: [NSUnderlyingErrorKey: wrapped])
    for error in [lost, wrapped, twice] {
      XCTAssertEqual(FailureMapper.thrown(error), FailureMapper.url(NSURLErrorNetworkConnectionLost))
    }
    XCTAssertEqual(FailureMapper.thrown(NSError(domain: "Other", code: 1))?.failure.kind, .source)
  }

  /// AVPlayer says -11867 of a text that isn't there, and of a film whose text was switched off. So the server is asked
  /// about a text that is on, and the film gets another try where that isn't it. Each of the two was mended once, and the
  /// other one broke by it.
  func testAFilmThatCanNoLongerBePlayedIsAskedAboutAndTriedAgain() {
    let beneath = NSError(domain: "CoreMediaErrorDomain", code: -12880)
    let error = NSError(
      domain: "AVFoundationErrorDomain", code: -11867, userInfo: [NSUnderlyingErrorKey: beneath])
    for finding in [
      FailureMapper.item(error),
      FailureMapper.aether(kind: "nativeItemFailed", domain: error.domain, code: error.code),
    ] {
      XCTAssertEqual(FailureMapper.question(about: finding, hasText: true, isTextOn: true), 4)
      XCTAssertNil(FailureMapper.question(about: finding, hasText: true, isTextOn: false))
      XCTAssertNil(FailureMapper.question(about: finding, hasText: false, isTextOn: false))
      XCTAssertEqual(finding.cause, .connection)
    }
  }

  func testTheServerIsAskedOnlyWhereItsAnswerMayHelp() {
    let unknown = FailureMapper.aether(kind: "nativeItemFailed", domain: "AVFoundationErrorDomain", code: -11800)
    XCTAssertEqual(FailureMapper.question(about: unknown, hasText: false, isTextOn: false), 8)
    XCTAssertEqual(FailureMapper.question(about: FailureMapper.http(404), hasText: true, isTextOn: false), 8)
    XCTAssertNil(FailureMapper.question(about: FailureMapper.http(404), hasText: false, isTextOn: false))
    XCTAssertNil(FailureMapper.question(about: FailureMapper.lostConnection, hasText: true, isTextOn: true))
    XCTAssertNil(FailureMapper.question(about: FailureMapper.notForAVPlayer, hasText: true, isTextOn: true))
  }

  /// What AVPlayer says of a playlist or of its segments, the outer code and the one beneath, measured on macOS 27. The
  /// outer one is the same for a link that has run out and for a server in trouble.
  func testAVPlayersErrorsAreReadDownToTheServersAnswer() {
    let rows: [(outer: (String, Int), beneath: (String, Int), status: Int?, cause: FailureMapper.Cause)] = [
      ((NSURLErrorDomain, -1013), ("CoreMediaErrorDomain", -16840), 401, .refused),
      ((NSURLErrorDomain, -1102), ("CoreMediaErrorDomain", -12660), 403, .refused),
      ((NSURLErrorDomain, -1100), ("CoreMediaErrorDomain", -12938), 404, .refused),
      ((NSURLErrorDomain, -1008), ("CoreMediaErrorDomain", -12668), 410, .refused),
      ((NSURLErrorDomain, -1008), ("CoreMediaErrorDomain", -16847), nil, .connection),
      ((NSURLErrorDomain, -1008), ("CoreMediaErrorDomain", -16849), nil, .connection),
      ((NSURLErrorDomain, -1004), (NSURLErrorDomain, -1004), nil, .connection),
      // An encoder that has stopped.
      (("AVFoundationErrorDomain", -11866), ("CoreMediaErrorDomain", -12888), nil, .connection),
      // What the server has said counts more than what AVPlayer calls it.
      (("AVFoundationErrorDomain", -11867), ("CoreMediaErrorDomain", -12660), 403, .refused),
      // A server that says nothing.
      (("AVFoundationErrorDomain", -11800), ("CoreMediaErrorDomain", -16839), nil, .connection),
    ]
    for (outer, beneath, status, cause) in rows {
      let inner = NSError(domain: beneath.0, code: beneath.1)
      let error = NSError(domain: outer.0, code: outer.1, userInfo: [NSUnderlyingErrorKey: inner])
      let finding = FailureMapper.item(error)
      XCTAssertEqual(finding.failure.kind, status == 403 || status == 410 ? .expired : .network, "\(outer)")
      XCTAssertEqual(finding.failure.httpStatus, status, "\(outer)")
      XCTAssertEqual(finding.cause, cause, "\(outer)")
      XCTAssertEqual(FailureMapper.thrown(error), finding, "\(outer)")
    }
  }

  func testAnItemsOtherErrorsAreWhatTheEngineWouldCallThem() {
    for (domain, code) in [("AVFoundationErrorDomain", -11833), ("CoreMediaErrorDomain", -12909), ("Other", 1)] {
      XCTAssertEqual(
        FailureMapper.item(NSError(domain: domain, code: code)),
        FailureMapper.aether(kind: "nativeItemFailed", domain: domain, code: code), domain)
    }
    XCTAssertEqual(FailureMapper.item(nil), FailureMapper.lostConnection, "it broke off, and nobody says why")
  }

  func testACancelledLoadIsNoFailure() {
    XCTAssertNil(FailureMapper.thrown(CancellationError()))
    XCTAssertNil(FailureMapper.thrown(URLError(.cancelled)))
  }

  func testAVPlayersErrorLogGivesItsStatus() {
    let rows: [(Int, String?, Int?)] = [
      (403, nil, 403), (404, "anything", 404), (-12660, nil, 403), (-12938, nil, 404),
      (-12938, "HTTP 410: Gone", 410), (-1, "HTTP 503: Service Unavailable", 503), (-12889, "No response", nil),
      (200, nil, nil), (-1, "HTTP 2002", nil), (-1, "HTTP 302: Found", nil), (0, nil, nil),
    ]
    for (code, comment, status) in rows {
      let finding = FailureMapper.errorLog(code: code, comment: comment)
      XCTAssertEqual(finding, status.map(FailureMapper.http), "\(code) \(comment ?? "")")
    }
  }

  func testTheEnginesSideReportsHaveTheirFailures() {
    XCTAssertEqual(FailureMapper.lostConnection.failure.kind, .network)
    XCTAssertEqual(FailureMapper.lostConnection.cause, .connection)
    XCTAssertEqual(FailureMapper.droppedSound.failure.kind, .decoder)
    XCTAssertEqual(FailureMapper.silence(30).failure.kind, .network)
    XCTAssertEqual(FailureMapper.silence(30).cause, .connection)
  }

  func testAnEngineThatStillTriesSaysSo() {
    XCTAssertTrue(FailureMapper.http(403).whileTheEngineTries.failure.recoverable)
    XCTAssertEqual(FailureMapper.http(403).whileTheEngineTries.failure.kind, .expired)
    XCTAssertEqual(FailureMapper.http(401).whileTheEngineTries.failure.kind, .network)
  }

  // MARK: mpv

  func testMpvsErrorsMeanWhatThePlanSays() {
    let refused = FailureMapper.http(410)
    let gone = FailureMapper.http(404)
    let lost = FailureMapper.lostConnection
    let rows: [(String, FailureMapper.Finding, SkyFailureKind, Cause)] = [
      ("-13 behind a status", FailureMapper.mpv(-13, before: refused), .expired, .refused),
      ("-13 behind another", FailureMapper.mpv(-13, before: gone), .network, .refused),
      ("-13 alone", FailureMapper.mpv(-13), .network, .connection),
      ("-13 for a file here", FailureMapper.mpv(-13, isLocal: true), .source, .lasting),
      ("-17 behind a status", FailureMapper.mpv(-17, before: refused), .expired, .refused),
      ("-17 behind a lost connection", FailureMapper.mpv(-17, before: lost), .network, .connection),
      ("-17 alone", FailureMapper.mpv(-17), .source, .unknownFormat),
      ("-16 without a decoder", FailureMapper.mpv(-16, missesDecoder: true), .decoder, .lasting),
      ("-16 with keys", FailureMapper.mpv(-16, hasKeys: true), .drm, .lasting),
      ("-16 with keys, but refused", FailureMapper.mpv(-16, before: refused, hasKeys: true), .expired, .refused),
      ("-16 alone", FailureMapper.mpv(-16), .source, .lasting),
      ("-18", FailureMapper.mpv(-18), .unsupported, .lasting),
      ("-14", FailureMapper.mpv(-14), .unknown, .lasting),
      ("-15", FailureMapper.mpv(-15), .unknown, .lasting),
      ("-20", FailureMapper.mpv(-20), .unknown, .lasting),
    ]
    for (name, finding, kind, cause) in rows {
      XCTAssertEqual(finding.failure.kind, kind, name)
      XCTAssertEqual(finding.cause, cause, name)
    }
    XCTAssertEqual(FailureMapper.mpv(-17).failure.message, "mpv -17")
    XCTAssertEqual(
      FailureMapper.mpv(-17, before: gone).failure,
      SkyFailure(
        kind: .network, message: "HTTP 404", httpStatus: 404))
  }

  // MARK: messages

  /// Whatever an engine puts into a name or a domain, only our own words and numbers get out.
  func testNoMessageRepeatsAnEnginesText() {
    let private1 = "https://film.example/a?token=private"
    var messages = kinds.flatMap { kind in
      [nil, private1, NSURLErrorDomain, "CoreMediaErrorDomain", "AetherEngine.HLSIngestError"].flatMap { domain in
        [nil, 5, -1009, -12660].map { FailureMapper.aether(kind: kind.0, domain: domain, code: $0).failure.message }
      }
    }
    messages.append(FailureMapper.aether(kind: private1, domain: private1, code: 1).failure.message)
    messages.append(
      FailureMapper.thrown(NSError(domain: private1, code: 1, userInfo: [NSLocalizedDescriptionKey: private1]))!
        .failure.message)
    messages.append(FailureMapper.errorLog(code: 0, comment: "HTTP 404 \(private1)")!.failure.message)
    for message in messages {
      XCTAssertFalse(message.isEmpty)
      XCTAssertLessThan(message.count, 100)
      for part in ["private", "://", "example", "token"] { XCTAssertFalse(message.contains(part), message) }
    }
    XCTAssertEqual(
      FailureMapper.aether(kind: "nativeItemFailed", domain: "CoreMediaErrorDomain", code: -12909).failure.message,
      "AetherEngine nativeItemFailed, CoreMediaErrorDomain -12909")
  }
}
