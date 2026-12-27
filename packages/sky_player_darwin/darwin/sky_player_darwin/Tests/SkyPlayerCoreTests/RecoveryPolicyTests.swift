import XCTest

@testable import SkyPlayerCore

final class RecoveryPolicyTests: XCTestCase {
  private let lost = FailureMapper.lostConnection

  private func reading(
    _ state: SkyPlaybackState = .buffering, at position: Double = 100, buffered: Double? = nil, paused: Bool = false,
    ready: Bool = true, network: Bool = true, bytes: Int64 = 0, window: ClosedRange<Double>? = nil, live: Bool = false,
    unseenAt: Double? = nil, seeking: Bool = false, on route: SkyRoute? = nil
  ) -> SkyReading {
    SkyReading(
      shown: SkySnapshot(
        state: state, paused: paused, positionMs: Int64(position * 1000), playing: state == .ready && !paused,
        durationMs: window == nil && !live ? 7_200_000 : 0, bufferedMs: Int64((buffered ?? position) * 1000),
        isSeekable: !live, isLive: window != nil || live, route: route,
        seekableStartMs: window.map { Int64($0.lowerBound * 1000) },
        seekableEndMs: window.map { Int64($0.upperBound * 1000) }),
      hasBeenReady: ready, pictureIsUp: state == .ready, isSeeking: seeking, bytes: bytes, hasNetwork: network,
      unseenAt: unseenAt)
  }

  /// A server that refuses every connection within a tenth of a second. Tells when the policy tried, and how it ended.
  private func outage(
    _ policy: inout RecoveryPolicy, _ finding: FailureMapper.Finding? = nil, on route: SkyRoute? = .aetherLoopback,
    from start: Double = 0, until end: Double, reading: SkyReading
  ) -> [String] {
    let finding = finding ?? lost
    var log: [String] = []
    var now = start
    var failsAt: Double? = start
    while now <= end + 0.001 {
      var step = RecoveryPolicy.Step.nothing
      if let at = failsAt, now >= at - 0.001 {
        failsAt = nil
        step = policy.failed(finding, on: route, reading: reading, now: now)
      } else {
        step = policy.look(at: reading, now: now)
      }
      switch step {
      case .nothing: break
      case .tell(let failure): log.append("told \(failure.kind) \(failure.recoverable) at \(round(now * 10) / 10)")
      case .tryAgain:
        log.append("try at \(round(now * 10) / 10)")
        failsAt = now + 0.1
      case .giveUp(let failure):
        log.append("\(failure.message), \(failure.recoverable) at \(round(now * 10) / 10)")
        return log
      case .fail(let finding):
        log.append("\(finding.failure.message) at \(round(now * 10) / 10)")
        return log
      }
      now += 0.1
    }
    return log
  }

  private func tries(_ log: [String]) -> [String] { log.filter { $0.hasPrefix("try") } }

  // MARK: which failure counts, and when

  func testBeforeTheFirstPictureALostConnectionIsTriedOnceMore() {
    for finding in [lost, FailureMapper.http(408), FailureMapper.http(429), FailureMapper.http(503)] {
      var policy = RecoveryPolicy()
      let log = outage(&policy, finding, until: 60, reading: reading(.opening, ready: false))
      XCTAssertEqual(log, ["try at 1.0", "\(finding.failure.message), false at 1.1"])
    }
  }

  func testBeforeTheFirstPictureAShortRetryAfterIsObeyed() {
    for (after, expected) in [(3.0, 3.0), (5, 5), (0, 1), (60, 1)] {
      var policy = RecoveryPolicy()
      let log = outage(&policy, busy(after), until: 60, reading: reading(.opening, ready: false))
      XCTAssertEqual(tries(log), ["try at \(expected)"], "\(after)")
    }
  }

  func testTheLastTenSecondsOfTheMinuteAreForATryWithoutAQuestion() {
    for (reading, isTorrent, ends) in [
      (self.reading(), false, 50.0), (self.reading(), true, 170), (self.reading(paused: true), false, nil),
      (self.reading(network: false), false, nil),
    ] as [(SkyReading, Bool, Double?)] {
      var policy = RecoveryPolicy(isTorrent: isTorrent)
      let whole = policy.timeToAsk
      XCTAssertEqual(whole, isTorrent ? 170 : 50)
      _ = policy.failed(lost, on: .aetherBypass, reading: reading, now: 0)
      for now in stride(from: 0.5, to: 200, by: 0.5) {
        if case .giveUp = policy.look(at: reading, now: now) { break }
        XCTAssertEqual(policy.timeToAsk, ends.map { max($0 - now, 0) } ?? whole, accuracy: 0.01, "at \(now)")
      }
    }
    var policy = RecoveryPolicy()
    for now in stride(from: 0, to: 55, by: 0.5) { _ = policy.look(at: reading(), now: now) }
    XCTAssertEqual(policy.timeToAsk, 50, "nothing has failed")
  }

  /// At once, after a second, and then every two seconds: the picture stands. The last one fails just as the minute ends.
  func testOnceItHasPlayedALostConnectionIsTriedForAMinute() {
    var policy = RecoveryPolicy()
    let log = outage(&policy, until: 100, reading: reading())
    XCTAssertEqual(
      tries(log).prefix(7),
      ["try at 0.0", "try at 1.1", "try at 3.2", "try at 5.3", "try at 7.4", "try at 9.5", "try at 11.6"])
    XCTAssertEqual(log.last, "The connection was lost, false at 60.1")
  }

  /// Each question counts at such a server.
  func testAServerInTroubleIsAskedMoreAndMoreSeldom() {
    for status in [408, 425, 429, 500, 503, 509] {
      var policy = RecoveryPolicy()
      let log = outage(&policy, FailureMapper.http(status), until: 100, reading: reading())
      XCTAssertEqual(
        tries(log).prefix(6), ["try at 1.0", "try at 3.1", "try at 7.2", "try at 15.3", "try at 23.4", "try at 31.5"])
      XCTAssertEqual(log.last, "HTTP \(status), false at 60.0")
    }
  }

  func testARetryAfterIsObeyedForHalfAMinuteAtMost() {
    for (after, second) in [(0.0, "try at 3.1"), (12, "try at 24.1"), (30, "try at 60.1"), (600, "try at 60.1")] {
      var policy = RecoveryPolicy(isTorrent: true)
      let log = outage(&policy, busy(after), until: 100, reading: reading())
      XCTAssertEqual(tries(log).dropFirst().first, second, "\(after)")
    }
  }

  private func busy(_ seconds: Double) -> FailureMapper.Finding {
    var finding = FailureMapper.http(503)
    finding.retryAfter = seconds
    return finding
  }

  /// The app looks for a new link.
  func testWhatIsGoneInOneFileCountsAtOnce() {
    for status in [401, 404, 410] {
      // AetherEngine has no route before its first pipeline is up.
      for route in SkyRoute.allCases + [nil] {
        for ready in [false, true] {
          var policy = RecoveryPolicy()
          XCTAssertEqual(
            outage(&policy, FailureMapper.http(status), on: route, until: 10, reading: reading(ready: ready)),
            ["HTTP \(status), false at 0.0"])
        }
      }
    }
  }

  /// Of a channel, a segment may be there a moment later. For a film mpv is told to, since it doesn't ask again.
  func testAPartThatIsGoneIsTriedThreeTimesWhereNobodyHasAskedAgain() {
    let live = 40...100.0
    for status in [401, 404, 410] {
      let gone = FailureMapper.http(status)
      for (route, window, isTried) in [
        (.mpv, nil, true), (.mpv, live, true), (.aetherBypass, live, true), (.aetherBypass, nil, false),
      ] as [(SkyRoute, ClosedRange<Double>?, Bool)] {
        var policy = RecoveryPolicy(hasParts: true)
        let log = outage(&policy, gone, on: route, until: 10, reading: reading(window: window))
        XCTAssertEqual(tries(log), isTried ? ["try at 0.0", "try at 2.0", "try at 4.0"] : [])
        XCTAssertEqual(log.last, "HTTP \(status), false at \(isTried ? 4.1 : 0.0)")

        policy = RecoveryPolicy(hasParts: true)
        XCTAssertEqual(
          outage(&policy, gone, on: route, until: 10, reading: reading(.opening, ready: false, window: window)),
          ["HTTP \(status), false at 0.0"])
      }
    }
  }

  func testALostPartIsTriedEveryTwoSeconds() {
    var policy = RecoveryPolicy(hasParts: true)
    let log = outage(&policy, until: 100, reading: reading())
    XCTAssertEqual(tries(log).prefix(5), ["try at 0.0", "try at 1.1", "try at 3.2", "try at 5.3", "try at 7.4"])
    XCTAssertEqual(log.last, "The connection was lost, false at 60.1")
  }

  // MARK: a server that shuts its door for a while

  func testAFilmThatHasPlayedOutlivesAForbiddenForAMinute() {
    for route in SkyRoute.allCases {
      for window in [nil, 40...100.0] {
        var policy = RecoveryPolicy()
        let log = outage(&policy, FailureMapper.http(403), on: route, until: 100, reading: reading(window: window))
        XCTAssertEqual(log.first, "told expired true at 0.0", "the app looks for a new link meanwhile")
        XCTAssertEqual(
          tries(log), [0.1, 5.1, 10.1, 15.1, 20.1, 30.1, 40.1, 50.1].map { "try at \($0)" }, "\(route)")
        XCTAssertEqual(log.last, "HTTP 403, false at 60.0")
        XCTAssertEqual(log.filter { $0.hasPrefix("told") }.count, 1)
      }
    }
  }

  /// Many servers say 403 of a part that they don't have, and the channel goes on at its edge.
  func testAChannelIsLoadedAnewBeforeTheAppHearsOfAForbidden() {
    for route in [SkyRoute.aetherBypass, .mpv] {
      var policy = RecoveryPolicy(hasParts: true)
      let log = outage(
        &policy, FailureMapper.http(403), on: route, until: 100, reading: reading(window: 40...100))
      XCTAssertEqual(log.prefix(3), ["try at 0.0", "told expired true at 0.1", "try at 5.0"])
      XCTAssertEqual(log.last, "HTTP 403, false at 60.0")
    }
  }

  func testBeforeTheFirstPictureAForbiddenCountsAtOnce() {
    for route in SkyRoute.allCases {
      var policy = RecoveryPolicy(isTorrent: true)
      XCTAssertEqual(
        outage(&policy, FailureMapper.http(403), on: route, until: 1, reading: reading(.opening, ready: false)),
        ["HTTP 403, false at 0.0"])
    }
  }

  func testInAPauseAServerThatForbidsIsLeftAlone() {
    var policy = RecoveryPolicy()
    let forbidden = FailureMapper.http(403)
    XCTAssertEqual(policy.failed(forbidden, on: .mpv, reading: reading(paused: true), now: 0), .nothing)
    for now in 1...4000 {
      XCTAssertEqual(policy.look(at: reading(paused: true), now: Double(now)), .nothing)
    }
    XCTAssertNil(policy.nextLook)
    XCTAssertEqual(policy.look(at: reading(), now: 4001), .tryAgain, "at once when it goes on")
    XCTAssertEqual(policy.failed(forbidden, on: .mpv, reading: reading(), now: 4002), .tell(told(forbidden)))
    XCTAssertEqual(policy.nextLook, 4006, "and then by the clock again")
  }

  func testAPauseInTheMiddleEndsTheAskingOfAServerThatForbids() {
    var policy = RecoveryPolicy()
    let forbidden = FailureMapper.http(403)
    XCTAssertEqual(policy.failed(forbidden, on: .mpv, reading: reading(), now: 0), .tell(told(forbidden)))
    XCTAssertEqual(policy.look(at: reading(), now: 0), .tryAgain)
    XCTAssertEqual(policy.failed(forbidden, on: .mpv, reading: reading(), now: 1), .nothing)
    XCTAssertEqual(policy.nextLook, 5)
    for now in 2...100 {
      XCTAssertEqual(policy.look(at: reading(paused: true), now: Double(now)), .nothing, "\(now) s")
    }
    XCTAssertEqual(policy.look(at: reading(), now: 101), .tryAgain)
  }

  /// A channel's server says 403 once, and then that it has lost a part. The part gets its own three tries.
  func testWhatWasForbiddenDoesNotCountForWhatIsGone() {
    var policy = RecoveryPolicy(hasParts: true)
    let gone = FailureMapper.http(404)
    _ = policy.failed(FailureMapper.http(403), on: .mpv, reading: reading(), now: 0)
    _ = policy.look(at: reading(), now: 0)
    var steps: [RecoveryPolicy.Step] = []
    for now in [1.0, 1.1, 3.2, 5.3] {
      steps.append(policy.failed(gone, on: .mpv, reading: reading(), now: now))
      if let next = policy.nextLook { steps.append(policy.look(at: reading(), now: next)) }
    }
    XCTAssertEqual(steps.filter { $0 == .tryAgain }.count, 3)
    XCTAssertEqual(steps.last, .giveUp(gone.failure))
  }

  func testWhatIsNotTheConnectionsFaultCountsAtOnce() {
    let findings = [
      FailureMapper.mpv(-17), FailureMapper.mpv(-16, hasKeys: true), FailureMapper.aether(kind: "storageExhausted"),
      FailureMapper.aether(kind: "sourceFabricatesRanges"), FailureMapper.aether(kind: "decryptionFailed"),
      FailureMapper.aether(kind: "sourceCertificateRejected", domain: NSURLErrorDomain, code: -1202),
      FailureMapper.aether(kind: "somethingNew"),
    ]
    for finding in findings {
      for ready in [false, true] {
        var policy = RecoveryPolicy(isTorrent: true)
        XCTAssertEqual(
          outage(&policy, finding, on: .mpv, until: 1, reading: reading(ready: ready)),
          ["\(finding.failure.message), false at 0.0"])
        XCTAssertFalse(policy.isTrying)
      }
    }
  }

  func testAChannelThatComesBackWithARefusalGetsItsThreeTriesToo() {
    var policy = RecoveryPolicy(hasParts: true)
    let (gone, live) = (FailureMapper.http(404), reading(window: 40...100))
    XCTAssertEqual(policy.failed(lost, on: .aetherBypass, reading: live, now: 0), .tryAgain)
    XCTAssertEqual(policy.failed(gone, on: .aetherBypass, reading: live, now: 0.1), .tryAgain)
    _ = policy.failed(gone, on: .aetherBypass, reading: live, now: 0.2)
    XCTAssertEqual(policy.nextLook ?? 0, 2.1, accuracy: 0.001)
  }

  /// The server is back, and the connection breaks again while the file opens. Engines call that a source they can't
  /// open. It has played, so its format isn't the reason.
  func testAnOpenThatBreaksOffInAnOutageBelongsToIt() {
    let words = [
      FailureMapper.aether(kind: "sourceOpenFailed", domain: "AetherEngine.DemuxerError", code: 0),
      FailureMapper.mpv(-17), FailureMapper.mpv(-16),
    ]
    for word in words {
      var policy = RecoveryPolicy()
      XCTAssertEqual(policy.failed(lost, on: .aetherLoopback, reading: reading(), now: 0), .tryAgain)
      let log = outage(&policy, word, on: nil, from: 0.5, until: 100, reading: reading())
      XCTAssertEqual(tries(log).prefix(3), ["try at 1.5", "try at 3.6", "try at 5.7"])
      XCTAssertEqual(log.last, "The connection was lost, false at 60.0")
      // As the old load's second word it changes nothing.
      policy = RecoveryPolicy()
      XCTAssertEqual(
        policy.failed(lost, on: .aetherLoopback, reading: reading(network: false), now: 0), .tell(told(lost)))
      XCTAssertEqual(policy.failed(word, on: nil, reading: reading(network: false), now: 0.1), .nothing)
    }
  }

  /// The server is back, and doesn't send the rest: the film can only begin again. That is news to the app.
  func testAFilmThatCannotGoOnAtItsPlaceIsNoLostConnection() {
    var policy = RecoveryPolicy()
    XCTAssertEqual(policy.failed(lost, on: .aetherLoopback, reading: reading(), now: 0), .tryAgain)
    let word = FailureMapper.wholeFileOnly
    XCTAssertFalse(word.failure.recoverable)
    XCTAssertEqual(policy.failed(word, on: .aetherLoopback, reading: reading(), now: 0.5), .giveUp(word.failure))
  }

  func testOutsideOfSuchAnOutageASourceThatCannotBeOpenedCounts() {
    let word = FailureMapper.mpv(-17)
    var policy = RecoveryPolicy(hasParts: true)
    let live = reading(window: 40...100)
    XCTAssertEqual(policy.failed(FailureMapper.http(404), on: .aetherBypass, reading: live, now: 0), .tryAgain)
    XCTAssertEqual(policy.failed(word, on: .aetherBypass, reading: live, now: 0.1), .giveUp(word.failure), "a refusal")

    policy = RecoveryPolicy()
    let opening = reading(.opening, ready: false)
    XCTAssertEqual(policy.failed(lost, on: .mpv, reading: opening, now: 0), .nothing)
    XCTAssertEqual(policy.look(at: opening, now: 1), .tryAgain)
    XCTAssertEqual(policy.failed(word, on: .mpv, reading: opening, now: 1.1), .giveUp(word.failure), "never seen yet")

    policy = RecoveryPolicy()
    XCTAssertEqual(policy.failed(lost, on: .mpv, reading: reading(), now: 0), .tryAgain)
    let noDecoder = FailureMapper.mpv(-16, missesDecoder: true)
    XCTAssertEqual(policy.failed(noDecoder, on: .mpv, reading: reading(), now: 0.1), .giveUp(noDecoder.failure))
  }

  private func told(_ finding: FailureMapper.Finding) -> SkyFailure { finding.whileTheEngineTries.failure }

  // MARK: a torrent

  func testATorrentHasThreeMinutesAndTriesTheSameBeforeItsFirstPicture() {
    for ready in [false, true] {
      var policy = RecoveryPolicy(isTorrent: true)
      let log = outage(&policy, until: 200, reading: reading(ready ? .buffering : .opening, ready: ready))
      XCTAssertEqual(tries(log).prefix(4), ["try at 0.0", "try at 1.1", "try at 3.2", "try at 5.3"])
      XCTAssertEqual(log.last, "The connection was lost, false at 180.0", "\(ready)")
    }
  }

  // MARK: a mute engine

  /// No line, no error, no byte. Ticks alone have to end it, even where the engine says that it plays.
  func testAnEngineThatSaysNothingIsGivenUpOn() {
    let rows: [(Bool, SkyPlaybackState, Double)] = [
      (false, .opening, 30), (false, .buffering, 60), (false, .ready, 60),
      (true, .opening, 180), (true, .buffering, 180), (true, .ready, 180),
    ]
    for (torrent, state, limit) in rows {
      var policy = RecoveryPolicy(isTorrent: torrent)
      var end: Double?
      for tick in 0...800 where end == nil {
        let now = Double(tick) * 0.25
        if case .giveUp(let failure) = policy.look(at: reading(state, ready: state != .opening), now: now) {
          XCTAssertEqual(failure.kind, .network)
          end = now
        }
      }
      XCTAssertEqual(end, limit, "\(torrent) \(state)")
    }
  }

  /// Each load fills its buffer and says that it plays, and the picture never moves.
  func testAPictureThatIsFrozenIsNotTakenForPlaying() {
    var policy = RecoveryPolicy()
    var loadedAt = 0.0
    var now = 0.0
    var end: Double?
    while now < 600, end == nil {
      let look = reading(.ready, buffered: 100 + min(now - loadedAt, 12) * 2)
      // The watch speaks up fifteen seconds after the last byte.
      let hasFailed = now - loadedAt == 27
      switch hasFailed ? policy.failed(lost, on: .mpv, reading: look, now: now) : policy.look(at: look, now: now) {
      case .giveUp: end = now
      case .tryAgain: loadedAt = now
      default: break
      }
      now += 0.25
    }
    XCTAssertEqual(end ?? 600, 72, accuracy: 1, "a minute since its last sign of life")
  }

  func testASlowLineIsNoDeadOne() {
    for ready in [false, true] {
      var policy = RecoveryPolicy()
      for tick in 0...4000 {
        let now = Double(tick) * 0.25
        let slow = reading(ready ? .buffering : .opening, ready: ready, bytes: Int64(now / 20))
        XCTAssertEqual(policy.look(at: slow, now: now), .nothing)
      }
    }
  }

  // MARK: sound without its picture

  /// After how many seconds of `story` it says that the picture doesn't come. Nil: never. Bytes come all the time, so no
  /// other limit is ever near.
  private func picturelessAt(_ story: (Double) -> SkyReading) -> Double? {
    var policy = RecoveryPolicy()
    for tick in 0...400 {
      let now = Double(tick) * 0.25
      var look = story(now)
      look.bytes = Int64(tick)
      if case .fail(let finding) = policy.look(at: look, now: now) {
        XCTAssertEqual(finding.failure.kind, .decoder)
        XCTAssertFalse(finding.failure.recoverable)
        XCTAssertEqual(finding.cause, .lasting, "another try would end the same")
        return now
      }
    }
    return nil
  }

  func testSoundThatPlaysWithoutItsPictureFailsAfterTwelveSeconds() {
    for (state, ready) in [(SkyPlaybackState.opening, false), (.buffering, true)] {
      XCTAssertEqual(picturelessAt { self.reading(state, ready: ready, unseenAt: $0) }, 12, "\(state)")
    }
    XCTAssertNil(picturelessAt { _ in self.reading(.opening, ready: false) }, "it is up, or nobody could see it")
  }

  /// In a pause and while it buffers its place stands. What it had played counts on afterwards, or a slow line would
  /// put the end off for good.
  func testOnlyWhatPlaysCountsAsWithoutAPicture() {
    XCTAssertNil(picturelessAt { _ in self.reading(.opening, ready: false, unseenAt: 3) })
    // Five seconds of sound, five of nothing.
    let stops = picturelessAt {
      let played = 5 * ($0 / 10).rounded(.down) + min($0.truncatingRemainder(dividingBy: 10), 5)
      return self.reading(.opening, ready: false, unseenAt: played)
    }
    XCTAssertEqual(stops ?? 0, 22, accuracy: 1)
  }

  func testTheTwelveSecondsBeginAnewWithAllThatBeginsAnew() {
    let events: [(name: String, SkyReading)] = [
      ("a picture, or another load", reading(ready: true)),
      ("a seek", reading(ready: true, unseenAt: 11, seeking: true)),
      ("another route", reading(ready: true, unseenAt: 11, on: .mpv)),
    ]
    for (name, event) in events {
      let end = picturelessAt { now in
        if now == 11 { return event }
        return self.reading(ready: true, unseenAt: now, on: now > 11 && name == "another route" ? .mpv : nil)
      }
      XCTAssertEqual(end ?? 0, 23, accuracy: 0.5, name)
    }
  }

  // MARK: the minute

  /// It is a minute of a standing picture, whenever the engine got round to saying why.
  func testTheMinuteBeginsWhenThePictureStops() {
    var policy = RecoveryPolicy()
    for tick in 0...60 { _ = policy.look(at: reading(.ready, at: Double(tick) / 4), now: Double(tick) / 4) }
    for tick in 61...120 { XCTAssertEqual(policy.look(at: reading(at: 15), now: Double(tick) / 4), .nothing) }
    // The watch speaks up after fifteen seconds of it.
    let log = outage(&policy, from: 30, until: 100, reading: reading(at: 15))
    XCTAssertEqual(log.last, "The connection was lost, false at 75.0")
  }

  func testWhileTheBufferPlaysOnNothingIsToldAndNothingEnds() {
    var policy = RecoveryPolicy()
    let step = policy.failed(lost.whileTheEngineTries, on: .aetherLoopback, reading: reading(.ready), now: 0)
    XCTAssertEqual(step, .nothing)
    for tick in 1...30 { XCTAssertEqual(policy.look(at: reading(.ready), now: Double(tick) / 4), .nothing) }
  }

  func testAReloadsFreshBytesDoNotStartTheMinuteAnew() {
    for ready in [false, true] {
      var policy = RecoveryPolicy(isTorrent: !ready)
      XCTAssertEqual(policy.failed(lost, on: .mpv, reading: reading(ready: ready), now: 0), .tryAgain)
      var end: Double?
      for tick in 1...800 where end == nil {
        let now = Double(tick) * 0.25
        // Every load asks for the playlist first, gets it, and then nothing more.
        let bytes: Int64 = tick % 20 < 10 ? 0 : 5000
        switch policy.look(at: reading(ready ? .buffering : .opening, ready: ready, bytes: bytes), now: now) {
        case .giveUp: end = now
        case .tryAgain: _ = policy.failed(lost, on: .mpv, reading: reading(ready: ready), now: now)
        default: break
        }
      }
      // Before the first picture the first playlist did count: it was more than there had ever been.
      XCTAssertEqual(try XCTUnwrap(end), ready ? 60 : 182.5, accuracy: 0.3)
    }
  }

  func testAConnectionThatComesAndGoesEndsToo() {
    var policy = RecoveryPolicy()
    var end: Double?
    var stood = 0.0
    var place = 100.0
    for tick in 0...4000 where end == nil {
      let now = Double(tick) * 0.25
      let plays = now.truncatingRemainder(dividingBy: 25) < 5
      if plays { place += 0.25 } else { stood += 0.25 }
      let look = reading(plays ? .ready : .buffering, at: place, buffered: 200)
      if now.truncatingRemainder(dividingBy: 25) == 5 { _ = policy.failed(lost, on: .mpv, reading: look, now: now) }
      if case .giveUp = policy.look(at: look, now: now) { end = now }
    }
    XCTAssertNotNil(end, "five seconds of playback now and then would keep it going for ever")
    XCTAssertEqual(stood, 60, accuracy: 2)
  }

  func testTenSecondsOfPlaybackStartItAfresh() {
    for (seconds, isAfresh) in [(9.0, false), (11, true)] {
      var policy = RecoveryPolicy()
      _ = outage(&policy, until: 43, reading: reading())
      XCTAssertEqual(policy.look(at: reading(), now: 43.1), .tryAgain)
      // And this one works.
      var now = 43.25
      while now < 43.25 + seconds {
        XCTAssertEqual(policy.look(at: reading(.ready, at: now), now: now), .nothing)
        now += 0.25
      }
      XCTAssertEqual(policy.isTrying, !isAfresh, "\(seconds)")
      let log = outage(&policy, from: now, until: now + 100, reading: reading())
      let end = try? XCTUnwrap(log.last?.split(separator: " ").last.flatMap { Double($0) })
      XCTAssertEqual((end ?? 0) - now, isAfresh ? 60 : 17, accuracy: 0.6, "\(seconds)")
      XCTAssertTrue(
        log.contains { $0.hasPrefix("told") }, "the picture has moved, so the app shows no trouble any more")
    }
  }

  /// An engine's news and the timer can ask twice in the same moment.
  /// The buffer goes back with the viewer. Else the outage would stay open until the film is where it was before, and
  /// the next short one would end it.
  func testTenSecondsOfPlaybackCountAlsoWhereTheViewerHasGoneBackTo() {
    var policy = RecoveryPolicy()
    _ = outage(&policy, until: 40, reading: reading())
    for now in stride(from: 40.25, to: 46, by: 0.25) {
      _ = policy.look(at: reading(.ready, at: 60 + now, buffered: 130), now: now)
    }
    XCTAssertTrue(policy.isTrying, "a buffer that plays on proves nothing")
    for now in stride(from: 46.0, through: 57, by: 0.25) {
      _ = policy.look(at: reading(.ready, at: now - 26, buffered: now - 16), now: now)
    }
    XCTAssertFalse(policy.isTrying)
  }

  func testALookBetweenTwoPicturesDoesNotStartTheTenSecondsAnew() {
    var policy = RecoveryPolicy()
    XCTAssertEqual(policy.failed(lost, on: .mpv, reading: reading(), now: 0), .tryAgain)
    for tick in 1...60 {
      let now = Double(tick) / 4
      let look = reading(.ready, at: 100 + now, buffered: 110 + 2 * now)
      XCTAssertEqual(policy.look(at: look, now: now), .nothing)
      XCTAssertEqual(policy.look(at: look, now: now + 0.001), .nothing)
    }
    XCTAssertFalse(policy.isTrying)
  }

  /// A channel whose encoder died still serves its last segments. Each load would play them, and never end.
  func testAChannelThatRepeatsItselfIsGivenUpOn() {
    var policy = RecoveryPolicy()
    var end: Double?
    var now = 0.0
    var loadedAt: Double?
    while now < 600, end == nil {
      // Seventeen seconds of old pictures after each load, and then nothing. Its window never moves.
      let repeats = loadedAt.map { now - $0 < 17 } ?? false
      let step = policy.look(at: reading(repeats ? .ready : .buffering, at: now, window: 40...100), now: now)
      switch step {
      case .giveUp: end = now
      case .tryAgain: loadedAt = now
      default: break
      }
      if loadedAt.map({ now - $0 == 23 }) ?? (now == 6) {
        if case .tryAgain = policy.failed(lost, on: .aetherBypass, reading: reading(window: 40...100), now: now) {
          loadedAt = now
        }
      }
      now += 0.25
    }
    XCTAssertNotNil(end)
    XCTAssertLessThan(end ?? 600, 300)
  }

  /// mpv tells no window, so nobody knows how much of what comes is old: each load brings the last segments again.
  func testWithoutAWindowAChannelHasToPlayOnBehindWhatALoadBrings() {
    for comesBack in [false, true] {
      var policy = RecoveryPolicy()
      var loads = 1
      var (loadedAt, start, held, played, now) = (0.0, 100.0, 0.0, 0.0, 0.0)
      var end: Double?
      while now < 400, end == nil {
        // On a slow line eighteen seconds of old segments trickle in, and then new ones come or don't.
        let isDead = !comesBack || loads == 1
        held = isDead ? min(held + 0.3, 18) : held + 0.3
        let plays = played + 0.25 <= held
        if plays { played += 0.25 }
        let look = reading(plays ? .ready : .buffering, at: start + played, buffered: start + held, live: true)
        let hasFailed = isDead && now - loadedAt == 24
        switch hasFailed ? policy.failed(lost, on: .mpv, reading: look, now: now) : policy.look(at: look, now: now) {
        case .giveUp: end = now
        case .tryAgain:
          loads += 1
          (loadedAt, start, held, played) = (now, start + played, 0, 0)
        default: break
        }
        now += 0.25
      }
      XCTAssertEqual(end == nil, comesBack, "\(end ?? 0)")
      XCTAssertFalse(policy.isTrying)
      if !comesBack { XCTAssertLessThan(end ?? 400, 300) }
    }
  }

  func testAChannelThatMovesOnIsWellAgain() {
    var policy = RecoveryPolicy()
    XCTAssertEqual(policy.failed(lost, on: .aetherBypass, reading: reading(window: 40...100), now: 0), .tryAgain)
    for tick in 1...100 {
      let now = Double(tick) * 0.25
      _ = policy.look(at: reading(.ready, at: 100 + now, window: (40 + now)...(100 + now)), now: now)
    }
    XCTAssertFalse(policy.isTrying)
  }

  // MARK: who waits

  func testInAPauseItTriesEveryTenSecondsAndNeverGivesUp() {
    var policy = RecoveryPolicy()
    let log = outage(&policy, until: 600, reading: reading(paused: true))
    XCTAssertEqual(log.prefix(3), ["try at 10.0", "try at 20.1", "try at 30.2"])
    XCTAssertEqual(log.count, 59, "and nothing else, no word to the app either: \(log.last ?? "")")
  }

  /// Each try is a whole new load, and a pause can last a night.
  func testAfterTenMinutesOfPauseItWaitsForTheViewer() {
    for hasNetwork in [true, false] {
      var policy = RecoveryPolicy()
      let log = outage(&policy, until: 4000, reading: reading(paused: true, network: hasNetwork))
      XCTAssertEqual(log.count, 60)
      XCTAssertEqual(log.last, "try at 605.9")
      XCTAssertNil(policy.nextLook, "no timer")
      XCTAssertTrue(policy.isBetweenTries)
      XCTAssertTrue(policy.isTrying, "it hasn't failed either")
      XCTAssertEqual(policy.failed(lost, on: .mpv, reading: reading(paused: true), now: 4001), .nothing)

      XCTAssertEqual(policy.look(at: reading(network: hasNetwork), now: 30_000), .tryAgain, "and then at once")
      XCTAssertFalse(policy.isBetweenTries)
      // The next pause has its own ten minutes.
      _ = policy.failed(lost, on: .mpv, reading: reading(paused: true, network: hasNetwork), now: 30_000.1)
      XCTAssertEqual(policy.nextLook ?? 0, 30_010.1, accuracy: 0.001)
    }
  }

  /// Who drags the bar in a pause waits for the picture there, also where the break is long over.
  func testASeekInAPauseIsTriedAtOnceAndThenAtThePausesPace() {
    func paused(seeking: Bool) -> SkyReading {
      var reading = reading(paused: true)
      reading.isSeeking = seeking
      return reading
    }
    // The engine notices its loss because of the seek.
    var policy = RecoveryPolicy()
    XCTAssertEqual(policy.look(at: paused(seeking: false), now: 0), .nothing)
    XCTAssertEqual(policy.look(at: paused(seeking: true), now: 1), .nothing)
    XCTAssertEqual(policy.failed(lost, on: .mpv, reading: paused(seeking: true), now: 1.1), .tryAgain)
    XCTAssertEqual(policy.failed(lost, on: .mpv, reading: paused(seeking: true), now: 1.2), .nothing)
    XCTAssertEqual(policy.nextLook ?? 0, 11.2, accuracy: 0.001)

    // It has noticed it long before, and the tries have ended.
    for length in [25.0, 2000] {
      policy = RecoveryPolicy()
      _ = outage(&policy, until: length, reading: paused(seeking: false))
      XCTAssertTrue(policy.isBetweenTries)
      XCTAssertEqual(policy.look(at: paused(seeking: true), now: length + 1), .tryAgain, "after \(length) s")
      XCTAssertEqual(policy.failed(lost, on: .mpv, reading: paused(seeking: true), now: length + 1.1), .nothing)
      XCTAssertEqual(policy.nextLook ?? 0, length + 11.1, accuracy: 0.001)
    }
  }

  /// The server went and came back while the film was opened in a pause. Its picture is up, and only needs a moment.
  func testAnOutageThatIsOverIsNotToldAtThePlayBehindIt() {
    var policy = RecoveryPolicy()
    XCTAssertEqual(
      policy.failed(lost, on: .aetherLoopback, reading: reading(.opening, paused: true, ready: false), now: 0), .nothing
    )
    XCTAssertEqual(policy.look(at: reading(.opening, paused: true, ready: false), now: 1), .tryAgain)
    for now in 2...30 {
      XCTAssertEqual(policy.look(at: reading(.ready, paused: true), now: Double(now)), .nothing)
    }
    // It has been asked to play, and hasn't moved yet.
    var asked = reading(.ready)
    asked.shown.playing = false
    XCTAssertEqual(policy.look(at: asked, now: 30.1), .nothing)
    XCTAssertEqual(policy.look(at: asked, now: 31), .nothing)
    XCTAssertEqual(policy.look(at: asked, now: 32.2), .tell(told(lost)), "but if it stands")
  }

  /// In a pause no timer runs. The shell sets one for this moment alone.
  func testItSaysWhenItWantsToBeAskedNext() {
    var policy = RecoveryPolicy()
    XCTAssertNil(policy.nextLook)
    XCTAssertEqual(policy.failed(lost, on: .mpv, reading: reading(paused: true), now: 100), .nothing)
    XCTAssertTrue(policy.isTrying)
    for turn in 1...50 {
      let due = 100 + Double(turn) * 10
      XCTAssertEqual(policy.nextLook, due)
      XCTAssertEqual(policy.look(at: reading(paused: true), now: due), .tryAgain, "turn \(turn)")
      XCTAssertNil(policy.nextLook, "the load is under way")
      XCTAssertEqual(policy.failed(lost, on: .mpv, reading: reading(paused: true), now: due), .nothing)
    }
  }

  func testWhoComesBackFromAPauseGetsATryAtOnceAndAWholeMinute() {
    var policy = RecoveryPolicy()
    var log = outage(&policy, until: 50, reading: reading())
    XCTAssertEqual(tries(log).count, 25)
    log = outage(&policy, from: 50.1, until: 55, reading: reading(paused: true))
    XCTAssertEqual(tries(log), [])
    XCTAssertEqual(policy.look(at: reading(), now: 58), .tryAgain)
    log = outage(&policy, from: 58.1, until: 200, reading: reading())
    XCTAssertEqual(log.last, "The connection was lost, false at 118.0")
  }

  func testWithoutANetworkItTriesEveryTwoSecondsAndTheMinuteRests() {
    var policy = RecoveryPolicy()
    let log = outage(&policy, until: 300, reading: reading(network: false))
    XCTAssertEqual(tries(log).prefix(3), ["try at 2.0", "try at 4.1", "try at 6.2"])
    XCTAssertFalse(log.contains { $0.hasPrefix("The connection") })
    XCTAssertEqual(policy.failed(lost, on: .mpv, reading: reading(network: false), now: 301), .nothing)
    XCTAssertEqual(policy.look(at: reading(), now: 301.1), .tryAgain, "the network is back")
  }

  // MARK: what the app hears

  func testTheAppHearsOfAnOutageOnceAndWhenThePictureStopsForIt() {
    var policy = RecoveryPolicy()
    let log = outage(&policy, until: 59, reading: reading())
    XCTAssertEqual(log.filter { $0.hasPrefix("told") }, ["told network true at 0.1"])
  }

  /// It takes "Reconnecting…" away as soon as the picture moves. An outage lasts until ten seconds have played.
  func testTheAppHearsAgainWhenThePictureHasMovedAndStops() {
    var policy = RecoveryPolicy()
    XCTAssertEqual(policy.failed(lost, on: .mpv, reading: reading(), now: 0), .tryAgain)
    XCTAssertEqual(policy.look(at: reading(), now: 0.25), .tell(told(lost)))
    for tick in 2...8 {
      let now = Double(tick) / 4
      XCTAssertEqual(policy.look(at: reading(.ready, at: 100 + now, buffered: 130), now: now), .nothing)
    }
    // It may only be on its way to another place: people go back a few seconds then.
    for tick in 9...15 { XCTAssertEqual(policy.look(at: reading(at: 102), now: Double(tick) / 4), .nothing) }
    XCTAssertEqual(policy.look(at: reading(at: 102), now: 4), .tell(told(lost)))
    for tick in 17...40 { XCTAssertEqual(policy.look(at: reading(at: 102), now: Double(tick) / 4), .nothing) }

    for tick in 41...48 {
      let now = Double(tick) / 4
      XCTAssertEqual(policy.look(at: reading(.ready, at: 92 + now, buffered: 130), now: now), .nothing)
    }
    XCTAssertEqual(policy.failed(lost, on: .mpv, reading: reading(at: 104), now: 12.25), .tell(told(lost)), "news")
  }

  /// The line was cut because the link has run out. Only a word of its own makes the app fetch a new one.
  func testAForbiddenBehindALostConnectionIsNewsOfItsOwn() {
    var policy = RecoveryPolicy()
    XCTAssertEqual(policy.failed(lost, on: .aetherLoopback, reading: reading(), now: 0), .tryAgain)
    XCTAssertEqual(policy.look(at: reading(), now: 0.25), .tell(told(lost)))
    let ban = FailureMapper.http(403)
    XCTAssertEqual(policy.failed(ban, on: .aetherLoopback, reading: reading(), now: 0.5), .tell(told(ban)))
    XCTAssertEqual(policy.look(at: reading(), now: 0.6), .tryAgain, "at once, as without the cut")
    let log = outage(&policy, ban, from: 0.7, until: 100, reading: reading())
    XCTAssertEqual(log.filter { $0.hasPrefix("told") }, [], "once")
    XCTAssertEqual(log.last, "HTTP 403, false at 60.0")
  }

  /// What it heard last counts: a word about the connection takes the search for a new link back.
  func testAForbiddenBehindAWordAboutTheConnectionIsNewsAgain() {
    var policy = RecoveryPolicy()
    let ban = FailureMapper.http(403)
    let (trying, away) = (ban.whileTheEngineTries, lost.whileTheEngineTries)
    XCTAssertEqual(policy.failed(trying, on: .aetherLoopback, reading: reading(), now: 0), .tell(told(ban)))
    for tick in 1...8 {
      let now = Double(tick) / 4
      XCTAssertEqual(policy.look(at: reading(.ready, at: 100 + now, buffered: 130), now: now), .nothing)
    }
    XCTAssertEqual(policy.failed(away, on: .aetherLoopback, reading: reading(at: 102), now: 2.25), .tell(told(lost)))
    XCTAssertEqual(policy.failed(trying, on: .aetherLoopback, reading: reading(at: 102), now: 2.5), .tell(told(ban)))
    XCTAssertEqual(policy.failed(trying, on: .aetherLoopback, reading: reading(at: 102), now: 2.75), .nothing, "once")
  }

  func testWhereTheAppKnowsOfAForbiddenALostConnectionBehindItIsNoNews() {
    var policy = RecoveryPolicy()
    let ban = FailureMapper.http(403)
    XCTAssertEqual(policy.failed(ban, on: .aetherLoopback, reading: reading(), now: 0), .tell(told(ban)))
    let log = outage(&policy, from: 0.1, until: 10, reading: reading())
    XCTAssertEqual(log.filter { $0.hasPrefix("told") }, [])
  }

  func testBeforeTheFirstPictureThereIsNothingToTell() {
    var policy = RecoveryPolicy(isTorrent: true)
    let log = outage(&policy, until: 100, reading: reading(.opening, ready: false))
    XCTAssertFalse(log.contains { $0.hasPrefix("told") })
  }

  // MARK: an engine that tries by itself

  func testWhileTheEngineTriesByItselfWeDoNotButTheMinuteRuns() {
    var policy = RecoveryPolicy()
    let trying = FailureMapper.http(403).whileTheEngineTries
    var said = [policy.failed(trying, on: .aetherLoopback, reading: reading(), now: 0)]
    XCTAssertTrue(policy.isTrying)
    for tick in 1...240 {
      let step = policy.look(at: reading(), now: Double(tick) * 0.25)
      if step != .nothing { said.append(step) }
    }
    let expired = SkyFailure(kind: .expired, message: "HTTP 403", httpStatus: 403)
    var told = expired
    told.recoverable = true
    XCTAssertEqual(said, [.tell(told), .giveUp(expired)])
  }

  /// The app hears of any link that is gone while the film plays, not only where the server says 403.
  func testALinkThatIsGoneIsNewsWhileWhatIsLoadedPlays() {
    for no in [FailureMapper.pageInstead, FailureMapper.http(404).asLinkGone, FailureMapper.http(410)] {
      var policy = RecoveryPolicy()
      let trying = no.whileTheEngineTries
      XCTAssertEqual(trying.failure.kind, .expired)
      let step = policy.failed(trying, on: .aetherLoopback, reading: reading(.ready, buffered: 130), now: 0)
      XCTAssertEqual(step, .tell(trying.failure))
      XCTAssertEqual(
        policy.failed(no, on: .aetherLoopback, reading: reading(at: 130), now: 40), .giveUp(no.failure),
        "and is given up as soon as the engine says so")
    }
  }

  /// It says once that it has trouble, and then a long buffer plays on. That is no sign that all is well.
  func testABufferThatPlaysOnIsNoRecovery() {
    var policy = RecoveryPolicy()
    let trying = lost.whileTheEngineTries
    var said = [policy.failed(trying, on: .aetherLoopback, reading: reading(.ready, buffered: 130), now: 0)]
    for tick in 1...120 {
      let now = Double(tick) / 4
      said.append(policy.look(at: reading(.ready, at: 100 + now, buffered: 130), now: now))
    }
    XCTAssertEqual(Set(said.map { "\($0)" }), ["nothing"])
    XCTAssertTrue(policy.isTrying)
    XCTAssertEqual(policy.look(at: reading(at: 130), now: 30.25), .tell(trying.failure))
    for tick in 122..<360 { XCTAssertEqual(policy.look(at: reading(at: 130), now: Double(tick) / 4), .nothing) }
    XCTAssertEqual(policy.look(at: reading(at: 130), now: 90), .giveUp(lost.failure))
  }

  func testAnEnginesLateWordDoesNotCancelTheNextTry() {
    var policy = RecoveryPolicy()
    XCTAssertEqual(policy.failed(lost, on: .mpv, reading: reading(), now: 0), .tryAgain)
    var told = lost.failure
    told.recoverable = true
    XCTAssertEqual(policy.failed(lost, on: .mpv, reading: reading(), now: 0.1), .tell(told))
    XCTAssertEqual(policy.nextLook, 1.1)
    XCTAssertEqual(policy.failed(lost, on: .mpv, reading: reading(), now: 0.2), .nothing, "the same load, said twice")
    XCTAssertEqual(policy.failed(lost.whileTheEngineTries, on: .mpv, reading: reading(), now: 0.3), .nothing)
    XCTAssertEqual(policy.nextLook, 1.1)
    let gone = FailureMapper.http(410)
    XCTAssertEqual(
      policy.failed(gone, on: .mpv, reading: reading(), now: 0.4), .giveUp(gone.failure),
      "but what is gone needs no other try")
  }

  // MARK: iOS stops the app without a word

  func testAnHourAwayDoesNotCountAndItTriesAtOnce() {
    var policy = RecoveryPolicy()
    _ = outage(&policy, until: 59.5, reading: reading())
    let back = 59.5 + 3600
    XCTAssertEqual(policy.look(at: reading(), now: back), .tryAgain, "the first tick gives nothing up")
    let log = outage(&policy, from: back + 0.1, until: back + 200, reading: reading())
    XCTAssertEqual(log.last, "The connection was lost, false at \(back + 60)")
  }

  /// The sockets died with the app. Their error can come before the first tick.
  func testAFailureRightAfterAnHourAwayIsTheFirstOneAgain() {
    var policy = RecoveryPolicy()
    let opening = reading(.opening, ready: false)
    XCTAssertEqual(policy.failed(lost, on: .aetherLoopback, reading: opening, now: 0), .nothing)
    XCTAssertEqual(policy.look(at: opening, now: 1), .tryAgain)
    XCTAssertEqual(policy.failed(lost, on: .aetherLoopback, reading: opening, now: 3601), .nothing)
    XCTAssertEqual(policy.look(at: opening, now: 3602), .tryAgain)
    XCTAssertEqual(policy.failed(lost, on: .aetherLoopback, reading: opening, now: 3602.1), .giveUp(lost.failure))
  }

  func testAMuteEngineIsNotGivenUpOnAfterAnHourAway() {
    for ready in [false, true] {
      var policy = RecoveryPolicy()
      let still = reading(ready ? .buffering : .opening, ready: ready)
      let limit = ready ? 60.0 : 30
      for tick in 0..<Int(limit * 4) { XCTAssertEqual(policy.look(at: still, now: Double(tick) / 4), .nothing) }
      XCTAssertEqual(policy.look(at: still, now: 4000), .nothing)
      XCTAssertEqual(policy.look(at: still, now: 4000.25), .nothing)
    }
  }

  // MARK: afterwards

  func testOnceItHasGivenUpItSaysNothingMore() {
    var policy = RecoveryPolicy()
    _ = outage(&policy, until: 100, reading: reading())
    XCTAssertFalse(policy.isTrying)
    XCTAssertNil(policy.nextLook)
    XCTAssertEqual(policy.failed(lost, on: .mpv, reading: reading(), now: 101), .nothing)
    for tick in 0...400 { XCTAssertEqual(policy.look(at: reading(), now: 102 + Double(tick) / 4), .nothing) }
  }
}
